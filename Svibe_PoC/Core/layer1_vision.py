"""
Svibe Layer 1 — Visual Compatibility Model
============================================
OpenCLIP-based fashion compatibility model fine-tuned with Triplet Margin
Loss on the Polyvore Outfits (disjoint) dataset.

Architecture::

    OpenCLIP ViT-B/32 (partially frozen)
        → 512-d visual features
        → Projection Head  512 → 256 → ReLU → Dropout → 128
        → L2-normalise
        → 128-d compatibility embedding

Training Strategy::

    Phase 1 — Warm-up   : random negatives for stable initial convergence
    Phase 2 — Mining     : semi-hard negative mining for fine-grained learning

Evaluation Metrics::

    - Pairwise Compatibility Accuracy  (CPA)
    - Fill-in-the-Blank Accuracy       (FITB)

Usage::

    python -m Core.layer1_vision --mode train
    python -m Core.layer1_vision --mode eval
    python -m Core.layer1_vision --mode demo
"""

import os
import json
import glob
import random
import logging
import argparse
from pathlib import Path
from typing import Dict, List, Optional, Any

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from torch.utils.data import Dataset, DataLoader
from PIL import Image
from tqdm import tqdm

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)


# ---------------------------------------------------------------------------
# Device
# ---------------------------------------------------------------------------
def get_device() -> torch.device:
    if torch.backends.mps.is_available():
        return torch.device("mps")
    if torch.cuda.is_available():
        return torch.device("cuda")
    return torch.device("cpu")


device = get_device()


# ---------------------------------------------------------------------------
# Model
# ---------------------------------------------------------------------------
class CompatibilityNet(nn.Module):
    """
    OpenCLIP backbone + trainable projection head.

    Freeze strategies
    -----------------
    ``full``    : freeze entire backbone — train projection head only (fast)
    ``partial`` : freeze all except last *N* transformer blocks (recommended)
    ``none``    : train everything (needs more data / compute)
    """

    def __init__(
        self,
        embedding_dim: int = 128,
        clip_model: str = "ViT-B-32",
        clip_pretrained: str = "laion2b_s34b_b79k",
        freeze_strategy: str = "partial",
        unfreeze_blocks: int = 2,
    ):
        super().__init__()
        import open_clip

        clip, _, self.preprocess = open_clip.create_model_and_transforms(
            clip_model, pretrained=clip_pretrained,
        )
        self.visual = clip.visual

        # Detect backbone output dimension
        with torch.no_grad():
            dummy = torch.randn(1, 3, 224, 224)
            out = self.visual(dummy)
            if isinstance(out, (tuple, list)):
                out = out[0]
            backbone_dim = out.shape[-1]

        self.backbone_dim = backbone_dim
        self.projection = nn.Sequential(
            nn.Linear(backbone_dim, 256),
            nn.ReLU(inplace=True),
            nn.Dropout(0.3),
            nn.Linear(256, embedding_dim),
        )

        self._apply_freeze(freeze_strategy, unfreeze_blocks)

    # ---- freezing ----

    def _apply_freeze(self, strategy: str, n_blocks: int):
        if strategy == "full":
            for p in self.visual.parameters():
                p.requires_grad = False
            logger.info("Backbone fully frozen — training projection head only.")
            return

        if strategy == "partial":
            for p in self.visual.parameters():
                p.requires_grad = False

            # Identify transformer blocks
            blocks = None
            if hasattr(self.visual, "transformer"):
                blocks = self.visual.transformer.resblocks
            elif hasattr(self.visual, "trunk"):
                trunk = self.visual.trunk
                if hasattr(trunk, "blocks"):
                    blocks = trunk.blocks

            if blocks is not None:
                total = len(blocks)
                for blk in blocks[total - n_blocks :]:
                    for p in blk.parameters():
                        p.requires_grad = True
                # Also unfreeze final layer-norm
                for name, mod in self.visual.named_modules():
                    if "ln_post" in name or "norm" in name and "ln_pre" not in name:
                        for p in mod.parameters():
                            p.requires_grad = True

            trainable = sum(p.numel() for p in self.parameters() if p.requires_grad)
            total_p = sum(p.numel() for p in self.parameters())
            logger.info(
                "Partial freeze: last %d blocks unfrozen — trainable %s / %s (%.1f%%)",
                n_blocks, f"{trainable:,}", f"{total_p:,}", trainable / total_p * 100,
            )
            return

        # strategy == "none"
        logger.info("No freezing — all parameters trainable.")

    # ---- forward ----

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        features = self.visual(x)
        if isinstance(features, (tuple, list)):
            features = features[0]
        return F.normalize(self.projection(features), p=2, dim=1)

    def get_preprocess(self):
        return self.preprocess


# ---------------------------------------------------------------------------
# Dataset — triplets with optional semi-hard mining
# ---------------------------------------------------------------------------
class PolyvoreOutfitDataset(Dataset):
    """
    Triplet sampler over outfit-grouped items.

    Modes
    -----
    ``random``    : random negative from a different outfit (Phase 1)
    ``semi_hard`` : sub-sampled semi-hard mining from cached embeddings (Phase 2)
    """

    def __init__(
        self,
        inventory_path: str,
        split: str = "train",
        transform=None,
        mining_mode: str = "random",
        cached_embeddings: Optional[Dict[str, np.ndarray]] = None,
        margin: float = 0.3,
        samples_per_epoch: int = 5000,
        neg_candidates: int = 50,
    ):
        self.transform = transform
        self.mining_mode = mining_mode
        self.cached_embeddings = cached_embeddings or {}
        self.margin = margin
        self.samples_per_epoch = samples_per_epoch
        self.neg_candidates = neg_candidates

        with open(inventory_path, "r") as f:
            data = json.load(f)

        items = [it for it in data if it.get("split") == split]

        self.outfit_to_items: Dict[str, List[Dict]] = {}
        for it in items:
            self.outfit_to_items.setdefault(it["outfit_id"], []).append(it)

        self.valid_outfits = [
            o for o, its in self.outfit_to_items.items() if len(its) >= 2
        ]
        self.all_outfits = list(self.outfit_to_items.keys())

        logger.info(
            "Dataset [%s]: %d items, %d valid outfits, mode=%s",
            split, len(items), len(self.valid_outfits), mining_mode,
        )

    def __len__(self) -> int:
        return self.samples_per_epoch

    def _load(self, item: Dict) -> Image.Image:
        return Image.open(item["image_path"]).convert("RGB")

    # ---- negative sampling ----

    def _random_neg(self, anchor_oid: str) -> Dict:
        oid = random.choice([o for o in self.all_outfits if o != anchor_oid])
        return random.choice(self.outfit_to_items[oid])

    def _semi_hard_neg(self, a_id: str, p_id: str, a_oid: str) -> Dict:
        a_emb = self.cached_embeddings.get(a_id)
        p_emb = self.cached_embeddings.get(p_id)
        if a_emb is None or p_emb is None:
            return self._random_neg(a_oid)

        d_ap = float(np.linalg.norm(a_emb - p_emb))

        neg_oids = [o for o in self.all_outfits if o != a_oid]
        sampled = random.sample(neg_oids, min(self.neg_candidates, len(neg_oids)))

        candidates = []
        for oid in sampled:
            item = random.choice(self.outfit_to_items[oid])
            n_emb = self.cached_embeddings.get(item["item_id"])
            if n_emb is not None:
                d_an = float(np.linalg.norm(a_emb - n_emb))
                candidates.append((d_an, item))

        # Prefer semi-hard (between d_ap and d_ap + margin)
        semi = [(d, it) for d, it in candidates if d_ap < d < d_ap + self.margin]
        if semi:
            semi.sort(key=lambda x: x[0])
            return semi[0][1]

        # Fallback: hardest usable negative
        hard = [(d, it) for d, it in candidates if d > d_ap]
        if hard:
            hard.sort(key=lambda x: x[0])
            return hard[0][1]

        return self._random_neg(a_oid)

    # ---- getitem ----

    def __getitem__(self, _idx: int):
        a_oid = random.choice(self.valid_outfits)
        a_item, p_item = random.sample(self.outfit_to_items[a_oid], 2)

        if self.mining_mode == "semi_hard" and self.cached_embeddings:
            n_item = self._semi_hard_neg(a_item["item_id"], p_item["item_id"], a_oid)
        else:
            n_item = self._random_neg(a_oid)

        a_img = self._load(a_item)
        p_img = self._load(p_item)
        n_img = self._load(n_item)

        if self.transform:
            a_img = self.transform(a_img)
            p_img = self.transform(p_img)
            n_img = self.transform(n_img)

        return a_img, p_img, n_img


# ---------------------------------------------------------------------------
# Embedding cache builder (for mining + evaluation)
# ---------------------------------------------------------------------------
def compute_all_embeddings(
    model: CompatibilityNet,
    inventory_path: str,
    split: str = "train",
    batch_size: int = 64,
) -> Dict[str, np.ndarray]:
    with open(inventory_path, "r") as f:
        data = json.load(f)

    items = [it for it in data if it.get("split") == split]
    transform = model.get_preprocess()
    model.eval()

    embeddings: Dict[str, np.ndarray] = {}
    for i in range(0, len(items), batch_size):
        chunk = items[i : i + batch_size]
        imgs, ids = [], []
        for it in chunk:
            try:
                imgs.append(transform(Image.open(it["image_path"]).convert("RGB")))
                ids.append(it["item_id"])
            except Exception:
                continue
        if not imgs:
            continue
        batch = torch.stack(imgs).to(device)
        with torch.no_grad():
            embs = model(batch).cpu().numpy()
        for iid, emb in zip(ids, embs):
            embeddings[iid] = emb

    return embeddings


# ---------------------------------------------------------------------------
# Training
# ---------------------------------------------------------------------------
def train_model(
    inventory_path: str = "data/polyvore_disjoint/inventory.json",
    save_path: str = "data/polyvore_disjoint/compatibility_model.pth",
    warmup_epochs: int = 3,
    mining_epochs: int = 7,
    batch_size: int = 32,
    lr: float = 1e-4,
    margin: float = 0.3,
    samples_per_epoch: int = 5000,
    freeze_strategy: str = "partial",
    unfreeze_blocks: int = 2,
) -> CompatibilityNet:
    """
    Two-phase training::

        Phase 1 — random negatives  (warmup_epochs)
        Phase 2 — semi-hard mining  (mining_epochs)
    """
    model = CompatibilityNet(freeze_strategy=freeze_strategy, unfreeze_blocks=unfreeze_blocks).to(device)
    transform = model.get_preprocess()

    # Differential LR: lower for backbone, full for projection head
    backbone_params = [p for p in model.visual.parameters() if p.requires_grad]
    proj_params = list(model.projection.parameters())

    optimizer = torch.optim.AdamW(
        [
            {"params": backbone_params, "lr": lr * 0.1},
            {"params": proj_params, "lr": lr},
        ],
        weight_decay=1e-4,
    )
    criterion = nn.TripletMarginLoss(margin=margin, p=2)
    total_epochs = warmup_epochs + mining_epochs
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=total_epochs)
    best_loss = float("inf")

    def _run_epoch(loader, desc):
        model.train()
        total, n = 0.0, 0
        for a, p, neg in tqdm(loader, desc=desc, leave=False):
            a, p, neg = a.to(device), p.to(device), neg.to(device)
            optimizer.zero_grad()
            loss = criterion(model(a), model(p), model(neg))
            loss.backward()
            nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            optimizer.step()
            total += loss.item()
            n += 1
        scheduler.step()
        return total / max(1, n)

    # ---- Phase 1 ----
    logger.info("=" * 60)
    logger.info("Phase 1: Warm-up (random negatives, %d epochs)", warmup_epochs)
    logger.info("=" * 60)

    ds = PolyvoreOutfitDataset(
        inventory_path, "train", transform,
        mining_mode="random", samples_per_epoch=samples_per_epoch,
    )
    loader = DataLoader(ds, batch_size=batch_size, shuffle=True, num_workers=0)

    for ep in range(1, warmup_epochs + 1):
        avg = _run_epoch(loader, f"Warm-up {ep}/{warmup_epochs}")
        logger.info("  Epoch %d  loss=%.4f", ep, avg)
        if avg < best_loss:
            best_loss = avg
            torch.save(model.state_dict(), save_path)

    # ---- Phase 2 ----
    logger.info("=" * 60)
    logger.info("Phase 2: Semi-hard mining (%d epochs)", mining_epochs)
    logger.info("=" * 60)

    best_mining_loss = float("inf")
    cached: Dict[str, np.ndarray] = {}
    for ep in range(1, mining_epochs + 1):
        if (ep - 1) % 2 == 0:
            logger.info("  Re-computing training embeddings for mining …")
            cached = compute_all_embeddings(model, inventory_path, "train")

        ds = PolyvoreOutfitDataset(
            inventory_path, "train", transform,
            mining_mode="semi_hard",
            cached_embeddings=cached,
            margin=margin,
            samples_per_epoch=samples_per_epoch,
        )
        loader = DataLoader(ds, batch_size=batch_size, shuffle=True, num_workers=0)

        avg = _run_epoch(loader, f"Mining {ep}/{mining_epochs}")
        logger.info("  Mining Epoch %d  loss=%.4f", ep, avg)
        if avg < best_mining_loss:
            best_mining_loss = avg
            torch.save(model.state_dict(), save_path)
            logger.info("  → New best mining loss, model saved.")

    logger.info("Training complete — best mining loss %.4f — saved to %s", best_mining_loss, save_path)
    return model


# ---------------------------------------------------------------------------
# Evaluation
# ---------------------------------------------------------------------------
def evaluate_cpa(
    model: CompatibilityNet,
    inventory_path: str,
    split: str = "test",
    n_trials: int = 1000,
) -> float:
    """
    Pairwise Compatibility Accuracy: for each trial, draw one positive pair
    (same outfit) and one negative pair (different outfits).  Correct if
    positive similarity > negative similarity.
    """
    with open(inventory_path, "r") as f:
        data = json.load(f)

    items = [it for it in data if it.get("split") == split]
    outfit_map: Dict[str, List[Dict]] = {}
    for it in items:
        outfit_map.setdefault(it["outfit_id"], []).append(it)

    valid = [o for o, v in outfit_map.items() if len(v) >= 2]
    all_oids = list(outfit_map.keys())

    if not valid:
        logger.warning("No 2+-item outfits for CPA on '%s' split — skipping.", split)
        return 0.0

    transform = model.get_preprocess()
    model.eval()

    correct = 0
    for _ in tqdm(range(n_trials), desc="CPA", leave=False):
        # positive pair
        oid = random.choice(valid)
        pa, pb = random.sample(outfit_map[oid], 2)
        # negative pair
        oa = random.choice(all_oids)
        ob = random.choice([o for o in all_oids if o != oa])
        na = random.choice(outfit_map[oa])
        nb = random.choice(outfit_map[ob])

        with torch.no_grad():
            def _emb(item):
                t = transform(Image.open(item["image_path"]).convert("RGB"))
                return model(t.unsqueeze(0).to(device))

            pos_sim = F.cosine_similarity(_emb(pa), _emb(pb)).item()
            neg_sim = F.cosine_similarity(_emb(na), _emb(nb)).item()

        if pos_sim > neg_sim:
            correct += 1

    acc = correct / n_trials
    logger.info("CPA (%s): %.2f%% (%d/%d)", split, acc * 100, correct, n_trials)
    return acc


def evaluate_fitb(
    model: CompatibilityNet,
    inventory_path: str,
    split: str = "test",
    n_trials: int = 500,
    n_cands: int = 4,
) -> float:
    """
    Fill-in-the-Blank: given an outfit minus one item, pick the correct
    missing piece from *n_cands* candidates (1 correct + distractors).
    """
    with open(inventory_path, "r") as f:
        data = json.load(f)

    items = [it for it in data if it.get("split") == split]
    outfit_map: Dict[str, List[Dict]] = {}
    for it in items:
        outfit_map.setdefault(it["outfit_id"], []).append(it)

    valid = [o for o, v in outfit_map.items() if len(v) >= 3]
    if len(valid) < 10:
        logger.warning("Not enough 3+-item outfits for FITB — skipping.")
        return 0.0

    transform = model.get_preprocess()
    model.eval()
    correct = 0

    for _ in tqdm(range(n_trials), desc="FITB", leave=False):
        oid = random.choice(valid)
        outfit_items = outfit_map[oid]
        ans_idx = random.randrange(len(outfit_items))
        answer = outfit_items[ans_idx]
        context = [it for i, it in enumerate(outfit_items) if i != ans_idx]

        with torch.no_grad():
            ctx_embs = []
            for it in context:
                t = transform(Image.open(it["image_path"]).convert("RGB"))
                ctx_embs.append(model(t.unsqueeze(0).to(device)))
            ctx_avg = F.normalize(torch.mean(torch.cat(ctx_embs), dim=0, keepdim=True), dim=1)

        distractors = random.sample(
            [it for it in items if it["outfit_id"] != oid],
            min(n_cands - 1, len(items) - len(outfit_items)),
        )
        cands = [answer] + distractors
        random.shuffle(cands)
        answer_pos = cands.index(answer)

        best_i, best_s = -1, -1.0
        with torch.no_grad():
            for ci, c in enumerate(cands):
                t = transform(Image.open(c["image_path"]).convert("RGB"))
                s = F.cosine_similarity(ctx_avg, model(t.unsqueeze(0).to(device))).item()
                if s > best_s:
                    best_s = s
                    best_i = ci

        if best_i == answer_pos:
            correct += 1

    acc = correct / n_trials
    logger.info("FITB (%s): %.2f%% (%d/%d)", split, acc * 100, correct, n_trials)
    return acc


def evaluate_model(
    model: CompatibilityNet,
    inventory_path: str,
    split: str = "test",
) -> Dict[str, float]:
    logger.info("=" * 60)
    logger.info("Evaluating on '%s' split", split)
    logger.info("=" * 60)
    cpa = evaluate_cpa(model, inventory_path, split)
    fitb = evaluate_fitb(model, inventory_path, split)
    results = {"cpa": cpa, "fitb": fitb}
    logger.info("CPA=%.2f%%  FITB=%.2f%%", cpa * 100, fitb * 100)
    return results


# ---------------------------------------------------------------------------
# Inference helpers
# ---------------------------------------------------------------------------
def load_model(
    checkpoint_path: str = "data/polyvore_disjoint/compatibility_model.pth",
    freeze_strategy: str = "full",
) -> CompatibilityNet:
    model = CompatibilityNet(freeze_strategy=freeze_strategy).to(device)
    if os.path.exists(checkpoint_path):
        model.load_state_dict(torch.load(checkpoint_path, map_location=device, weights_only=True))
        logger.info("Loaded checkpoint: %s", checkpoint_path)
    else:
        logger.warning("No checkpoint at %s — using untrained model.", checkpoint_path)
    model.eval()
    return model


def compute_compatibility(
    model: CompatibilityNet,
    path_a: str,
    path_b: str,
) -> float:
    """Pairwise compatibility score in [0, 100]."""
    transform = model.get_preprocess()
    model.eval()
    a = transform(Image.open(path_a).convert("RGB")).unsqueeze(0).to(device)
    b = transform(Image.open(path_b).convert("RGB")).unsqueeze(0).to(device)
    with torch.no_grad():
        sim = F.cosine_similarity(model(a), model(b)).item()
    return round(max(0.0, (sim + 1) / 2) * 100, 2)


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Svibe Layer 1: Visual Compatibility")
    parser.add_argument("--mode", choices=["train", "eval", "demo"], default="train")
    parser.add_argument("--inventory", default="data/polyvore_disjoint/inventory.json")
    parser.add_argument("--checkpoint", default="data/polyvore_disjoint/compatibility_model.pth")
    parser.add_argument("--warmup-epochs", type=int, default=3)
    parser.add_argument("--mining-epochs", type=int, default=7)
    parser.add_argument("--batch-size", type=int, default=32)
    parser.add_argument("--lr", type=float, default=1e-4)
    parser.add_argument("--freeze", choices=["full", "partial", "none"], default="partial")
    parser.add_argument("--unfreeze-blocks", type=int, default=2)
    parser.add_argument("--samples-per-epoch", type=int, default=5000)
    parser.add_argument("--skip-warmup", action="store_true",
                        help="Skip warm-up phase, resume mining from checkpoint")
    args = parser.parse_args()

    if args.mode == "train":
        m = train_model(
            inventory_path=args.inventory,
            save_path=args.checkpoint,
            warmup_epochs=0 if args.skip_warmup else args.warmup_epochs,
            mining_epochs=args.mining_epochs,
            batch_size=args.batch_size,
            lr=args.lr,
            freeze_strategy=args.freeze,
            unfreeze_blocks=args.unfreeze_blocks,
            samples_per_epoch=args.samples_per_epoch,
        )
        evaluate_model(m, args.inventory, split="valid")

    elif args.mode == "eval":
        m = load_model(args.checkpoint)
        for sp in ["valid", "test"]:
            evaluate_model(m, args.inventory, split=sp)

    elif args.mode == "demo":
        m = load_model(args.checkpoint)
        tops = sorted(glob.glob("data/demo_wardrobe/tops/*.*"))
        bottoms = sorted(glob.glob("data/demo_wardrobe/bottoms/*.*"))
        if tops and bottoms:
            print(f"\nCompatibility Matrix ({len(tops)} tops × {len(bottoms)} bottoms)")
            print("=" * 60)
            for t in tops:
                for b in bottoms:
                    s = compute_compatibility(m, t, b)
                    print(f"  {Path(t).stem:<8} × {Path(b).stem:<8} = {s:6.2f}")
