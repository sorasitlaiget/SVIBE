"""
Svibe Data Preparation Pipeline (Production)
=============================================
Independent preprocessing module that transforms raw fashion images into
structured, ML-ready metadata for the recommendation engine.

Pipeline Stages
---------------
1. **Download**    — Polyvore Outfits (disjoint) from HuggingFace
2. **Background**  — rembg background removal
3. **Embedding**   — OpenCLIP visual embedding (512-d)
4. **Colours**     — K-means dominant colour extraction (top-3)
5. **Attributes**  — Zero-shot classification (formality / warmth / sleeve length)
6. **Inventory**   — Persist structured metadata + embeddings

Usage::

    python -m Core.data_pipeline                     # full dataset
    python -m Core.data_pipeline --max-items 500     # dev subset
"""

import io
import os
import json
import logging
import argparse
from pathlib import Path
from typing import Dict, List, Tuple, Optional, Any, Set

import numpy as np
import torch
from PIL import Image
from tqdm import tqdm
from dotenv import load_dotenv

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
CLIP_MODEL = "ViT-B-32"
CLIP_PRETRAINED = "laion2b_s34b_b79k"
N_DOMINANT_COLORS = 3

ATTRIBUTE_PROMPTS: Dict[str, Dict[str, list]] = {
    "formality": {
        "labels": ["casual", "smart_casual", "business", "formal", "sport"],
        "prompts": [
            "a photo of casual everyday clothing",
            "a photo of smart casual clothing",
            "a photo of business professional clothing",
            "a photo of formal dressy clothing",
            "a photo of athletic sportswear",
        ],
    },
    "warmth": {
        "labels": ["light", "medium", "heavy"],
        "prompts": [
            "a photo of lightweight summer clothing",
            "a photo of medium weight clothing",
            "a photo of heavy warm winter clothing",
        ],
    },
    "sleeve_length": {
        "labels": ["sleeveless", "short_sleeve", "long_sleeve"],
        "prompts": [
            "a photo of sleeveless clothing",
            "a photo of short sleeve clothing",
            "a photo of long sleeve clothing",
        ],
    },
}

CATEGORY_MAP: Dict[int, str] = {
    1: "tops", 2: "bottoms", 3: "shoes", 4: "bags",
    5: "accessories", 6: "outerwear", 7: "all-body",
    8: "hats", 9: "scarves", 10: "sunglasses", 11: "jewellery",
}


# ---------------------------------------------------------------------------
# Device
# ---------------------------------------------------------------------------
def get_device() -> torch.device:
    if torch.backends.mps.is_available():
        return torch.device("mps")
    if torch.cuda.is_available():
        return torch.device("cuda")
    return torch.device("cpu")


# ---------------------------------------------------------------------------
# ItemProcessor — single-image feature extraction
# ---------------------------------------------------------------------------
class ItemProcessor:
    """
    Feature-extraction facade shared by both the Polyvore training pipeline
    and the user-wardrobe ingestion path.

    Lazy-loads heavy models (rembg, OpenCLIP) on first use.
    """

    def __init__(self, device: Optional[torch.device] = None):
        self.device = device or get_device()
        self._clip_model = None
        self._clip_preprocess = None
        self._clip_tokenizer = None
        self._text_cache: Dict[str, torch.Tensor] = {}
        self._rembg_session = None

    # ---- lazy loaders ----

    def _ensure_clip(self):
        if self._clip_model is not None:
            return
        import open_clip

        logger.info("Loading OpenCLIP %s (%s) on %s …", CLIP_MODEL, CLIP_PRETRAINED, self.device)
        model, _, preprocess = open_clip.create_model_and_transforms(
            CLIP_MODEL, pretrained=CLIP_PRETRAINED,
        )
        self._clip_model = model.to(self.device).eval()
        self._clip_preprocess = preprocess
        self._clip_tokenizer = open_clip.get_tokenizer(CLIP_MODEL)
        self._precompute_text_features()
        logger.info("OpenCLIP ready.")

    def _precompute_text_features(self):
        for attr, cfg in ATTRIBUTE_PROMPTS.items():
            tokens = self._clip_tokenizer(cfg["prompts"]).to(self.device)
            with torch.no_grad():
                feats = self._clip_model.encode_text(tokens)
                feats = feats / feats.norm(dim=-1, keepdim=True)
            self._text_cache[attr] = feats

    def _ensure_rembg(self):
        if self._rembg_session is not None:
            return
        from rembg import new_session

        self._rembg_session = new_session("u2net")
        logger.info("rembg session ready.")

    # ---- processing steps ----

    def remove_background(self, image: Image.Image) -> Image.Image:
        """Return RGBA image with transparent background."""
        self._ensure_rembg()
        from rembg import remove

        return remove(image, session=self._rembg_session)

    def extract_embedding(self, image: Image.Image) -> np.ndarray:
        """L2-normalised OpenCLIP embedding (512-d float32 ndarray)."""
        self._ensure_clip()
        tensor = self._clip_preprocess(image).unsqueeze(0).to(self.device)
        with torch.no_grad():
            feats = self._clip_model.encode_image(tensor)
            feats = feats / feats.norm(dim=-1, keepdim=True)
        return feats.cpu().numpy().astype(np.float32).flatten()

    def extract_dominant_colors(
        self,
        image: Image.Image,
        n_colors: int = N_DOMINANT_COLORS,
    ) -> List[List[int]]:
        """
        K-means dominant colours on foreground pixels.
        Uses alpha channel (rembg output) when available.
        Returns ``[[R,G,B], …]`` sorted by cluster size.
        """
        from sklearn.cluster import KMeans

        arr = np.array(image)

        if arr.ndim == 2:
            # grayscale
            arr = np.stack([arr] * 3, axis=-1)

        if arr.shape[2] == 4:
            mask = arr[:, :, 3] > 128
            pixels = arr[:, :, :3][mask]
        else:
            pixels = arr[:, :, :3].reshape(-1, 3)
            white = (pixels[:, 0] > 240) & (pixels[:, 1] > 240) & (pixels[:, 2] > 240)
            pixels = pixels[~white]

        if len(pixels) < n_colors:
            return [[128, 128, 128]] * n_colors

        km = KMeans(n_clusters=n_colors, n_init=10, random_state=42)
        km.fit(pixels)

        counts = np.bincount(km.labels_, minlength=n_colors)
        order = np.argsort(-counts)
        return [km.cluster_centers_[i].astype(int).tolist() for i in order]

    def classify_attributes(self, image: Image.Image) -> Dict[str, Any]:
        """
        Zero-shot attribute classification via OpenCLIP text–image similarity.
        Returns per-attribute ``{label, confidence, scores}`` dict.
        """
        self._ensure_clip()
        tensor = self._clip_preprocess(image).unsqueeze(0).to(self.device)

        with torch.no_grad():
            img_feat = self._clip_model.encode_image(tensor)
            img_feat = img_feat / img_feat.norm(dim=-1, keepdim=True)

        result: Dict[str, Any] = {}
        for attr, cfg in ATTRIBUTE_PROMPTS.items():
            sims = (img_feat @ self._text_cache[attr].T).squeeze(0)
            probs = sims.softmax(dim=0).cpu().numpy()
            best = int(np.argmax(probs))
            result[attr] = {
                "label": cfg["labels"][best],
                "confidence": round(float(probs[best]), 4),
                "scores": {
                    lab: round(float(p), 4)
                    for lab, p in zip(cfg["labels"], probs)
                },
            }
        return result

    # ---- full item pipeline ----

    def process(self, image: Image.Image) -> Dict[str, Any]:
        """
        Run the complete pipeline on a single image:
        rembg → embedding → K-means colours → zero-shot attributes.
        """
        image_nobg = self.remove_background(image)
        embedding = self.extract_embedding(image.convert("RGB"))
        colors = self.extract_dominant_colors(image_nobg)
        attributes = self.classify_attributes(image.convert("RGB"))

        return {
            "image_nobg": image_nobg,
            "embedding": embedding,
            "dominant_colors": colors,
            "attributes": attributes,
        }

    def get_preprocess(self):
        """Return the CLIP preprocessing transform (lazy-loaded)."""
        self._ensure_clip()
        return self._clip_preprocess


# ---------------------------------------------------------------------------
# PolyvorePipeline — full-dataset processing
# ---------------------------------------------------------------------------
class PolyvorePipeline:
    """
    End-to-end pipeline for the Polyvore Outfits **disjoint** dataset.

    Downloads, preprocesses and persists all data needed by Layer 1 training.
    Every stage is resumable: existing files / inventory entries are skipped.
    """

    def __init__(
        self,
        data_dir: str = "data/polyvore_disjoint",
        device: Optional[torch.device] = None,
    ):
        self.data_dir = Path(data_dir)
        self.images_dir = self.data_dir / "images"
        self.images_nobg_dir = self.data_dir / "images_nobg"
        self.processor = ItemProcessor(device=device)

        for d in (self.images_dir, self.images_nobg_dir):
            d.mkdir(parents=True, exist_ok=True)

    # ---- Stage 1: download ----

    def download_metadata(self) -> Tuple[Dict[str, list], Dict[str, Dict]]:
        """
        Download disjoint outfit JSONs and build an item-level lookup.

        Returns
        -------
        outfit_data : {split: [outfit_dict, …]}
        item_map    : {item_id: {outfit_id, split, category_id, category}}
        """
        from huggingface_hub import hf_hub_download, login

        load_dotenv()
        token = os.getenv("HF_TOKEN")
        if token:
            login(token=token)

        outfit_data: Dict[str, list] = {}
        for split, fname in [
            ("train", "disjoint/train.json"),
            ("valid", "disjoint/valid.json"),
            ("test", "disjoint/test.json"),
        ]:
            path = hf_hub_download(
                repo_id="mvasil/polyvore-outfits",
                filename=fname,
                repo_type="dataset",
            )
            with open(path, "r") as f:
                outfit_data[split] = json.load(f)

        item_map: Dict[str, Dict] = {}
        for split, outfits in outfit_data.items():
            for outfit in outfits:
                set_id = str(outfit["set_id"])
                for it in outfit["items"]:
                    iid = str(it["item_id"])
                    cid = it.get("categoryid", it.get("index", -1))
                    item_map[iid] = {
                        "outfit_id": set_id,
                        "split": split,
                        "category_id": cid,
                        "category": CATEGORY_MAP.get(cid, "unknown"),
                    }

        n_outfits = sum(len(v) for v in outfit_data.values())
        logger.info("Metadata: %d outfits, %d unique items", n_outfits, len(item_map))
        return outfit_data, item_map

    def download_images(
        self,
        item_map: Dict[str, Dict],
        max_items: Optional[int] = None,
    ) -> int:
        """Download item images from HuggingFace into ``images/``."""
        from datasets import load_dataset as hf_load

        logger.info("Loading Polyvore image dataset (this may take a while) …")
        target_ids = set(item_map.keys())

        # The HF dataset may expose all images in a single split
        try:
            dataset = hf_load("mvasil/polyvore-outfits", "disjoint", split="train")
        except Exception:
            dataset = hf_load("mvasil/polyvore-outfits", split="train")

        saved = 0
        for row in tqdm(dataset, desc="Downloading images"):
            iid = str(row["item_id"])
            if iid not in target_ids:
                continue

            img_path = self.images_dir / f"{iid}.jpg"
            if not img_path.exists():
                raw = row["image"]
                if isinstance(raw, dict) and "bytes" in raw:
                    img = Image.open(io.BytesIO(raw["bytes"]))
                elif isinstance(raw, Image.Image):
                    img = raw
                else:
                    img = Image.open(raw)
                img.convert("RGB").save(img_path, "JPEG", quality=95)

            saved += 1
            if max_items and saved >= max_items:
                break

        logger.info("Images ready: %d", saved)
        return saved

    # ---- Stages 2-5: process ----

    def process_all(
        self,
        item_map: Dict[str, Dict],
        max_items: Optional[int] = None,
    ) -> List[Dict]:
        """
        Run rembg + OpenCLIP + K-means + zero-shot on every downloaded image.
        Resumes from last checkpoint if interrupted.
        """
        inv_path = self.data_dir / "inventory.json"
        emb_path = self.data_dir / "embeddings.npy"
        idx_path = self.data_dir / "embeddings_index.json"

        # Load existing progress
        processed: Dict[str, Dict] = {}
        if inv_path.exists():
            with open(inv_path, "r") as f:
                for entry in json.load(f):
                    processed[entry["item_id"]] = entry

        embeddings: Dict[str, np.ndarray] = {}
        if emb_path.exists() and idx_path.exists():
            with open(idx_path, "r") as f:
                emb_idx = json.load(f)
            arr = np.load(emb_path)
            for iid, pos in emb_idx.items():
                embeddings[iid] = arr[pos]

        # Determine what still needs processing
        todo: List[Tuple[str, Dict, Path]] = []
        for iid, meta in item_map.items():
            img_path = self.images_dir / f"{iid}.jpg"
            if img_path.exists() and iid not in processed:
                todo.append((iid, meta, img_path))
                if max_items and len(todo) + len(processed) >= max_items:
                    break

        if todo:
            logger.info(
                "Processing %d new items (skipping %d already done) …",
                len(todo), len(processed),
            )

            for i, (iid, meta, img_path) in enumerate(tqdm(todo, desc="Feature extraction")):
                try:
                    image = Image.open(img_path).convert("RGB")
                    result = self.processor.process(image)

                    # Save background-removed image
                    nobg_path = self.images_nobg_dir / f"{iid}.png"
                    result["image_nobg"].save(nobg_path, "PNG")

                    processed[iid] = {
                        "item_id": iid,
                        "outfit_id": meta["outfit_id"],
                        "split": meta["split"],
                        "category_id": meta["category_id"],
                        "category": meta["category"],
                        "image_path": str(img_path),
                        "image_nobg_path": str(nobg_path),
                        "dominant_colors": result["dominant_colors"],
                        "attributes": result["attributes"],
                    }
                    embeddings[iid] = result["embedding"]

                    # Checkpoint every 200 items
                    if (i + 1) % 200 == 0:
                        self._checkpoint(processed, embeddings, inv_path, emb_path, idx_path)
                except Exception as exc:
                    logger.warning("Failed item %s: %s", iid, exc)

        self._checkpoint(processed, embeddings, inv_path, emb_path, idx_path)
        inventory = list(processed.values())
        logger.info("Inventory complete: %d items", len(inventory))
        return inventory

    @staticmethod
    def _checkpoint(processed, embeddings, inv_path, emb_path, idx_path):
        with open(inv_path, "w") as f:
            json.dump(list(processed.values()), f, indent=2)
        if embeddings:
            idx = {}
            arr = []
            for i, (k, v) in enumerate(embeddings.items()):
                idx[k] = i
                arr.append(v)
            np.save(emb_path, np.array(arr, dtype=np.float32))
            with open(idx_path, "w") as f:
                json.dump(idx, f)

    # ---- Orchestrator ----

    def run(self, max_items: Optional[int] = None) -> List[Dict]:
        logger.info("=" * 60)
        logger.info("Svibe Data Preparation Pipeline — Polyvore Disjoint")
        logger.info("=" * 60)

        outfit_data, item_map = self.download_metadata()
        self.download_images(item_map, max_items)
        inventory = self.process_all(item_map, max_items)

        splits: Dict[str, int] = {}
        for it in inventory:
            splits[it["split"]] = splits.get(it["split"], 0) + 1
        for s, c in sorted(splits.items()):
            logger.info("  %s: %d items", s, c)

        logger.info("=" * 60)
        return inventory


# ---------------------------------------------------------------------------
# WardrobeProcessor — user-submitted photos
# ---------------------------------------------------------------------------
class WardrobeProcessor:
    """
    Process user wardrobe images through the same pipeline as training data.

    Expects folder structure::

        data/demo_wardrobe/
        ├── tops/
        ├── bottoms/
        ├── outerwear/
        ├── all-body/
        ├── shoes/
        ├── bags/
        └── accessories/

    Each subfolder name maps to a semantic category.
    """

    FOLDER_TO_CATEGORY = {
        "tops": "tops",
        "bottoms": "bottoms",
        "outerwear": "outerwear",
        "all-body": "all-body",
        "shoes": "shoes",
        "bags": "bags",
        "hats": "hats",
        "jewellery": "jewellery",
        "sunglasses": "sunglasses",
        "scarves": "scarves",
        "belts": "belts",
        "watches": "watches",
        "ties": "ties",
    }

    def __init__(
        self,
        data_dir: str = "data/demo_wardrobe",
        output_dir: str = "data/user_wardrobe",
        device: Optional[torch.device] = None,
    ):
        self.data_dir = Path(data_dir)
        self.output_dir = Path(output_dir)
        self.output_dir.mkdir(parents=True, exist_ok=True)
        self.processor = ItemProcessor(device=device)
        self.inv_path = self.output_dir / "inventory.json"

    def process_image(
        self,
        image_path: str,
        category: str = "unknown",
        item_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        p = Path(image_path)
        if item_id is None:
            item_id = p.stem

        image = Image.open(p).convert("RGB")
        result = self.processor.process(image)

        nobg_path = self.output_dir / f"{item_id}_nobg.png"
        result["image_nobg"].save(nobg_path, "PNG")

        entry = {
            "item_id": item_id,
            "category": category,
            "image_path": str(p),
            "image_nobg_path": str(nobg_path),
            "dominant_colors": result["dominant_colors"],
            "attributes": result["attributes"],
            "embedding": result["embedding"].tolist(),
        }

        self._upsert(entry)
        return entry

    def process_all(self) -> List[Dict[str, Any]]:
        """Scan all category folders and process every image."""
        processed = []
        existing = self._load_inventory()
        existing_ids = {e["item_id"] for e in existing}

        for folder_name, category in self.FOLDER_TO_CATEGORY.items():
            folder = self.data_dir / folder_name
            if not folder.is_dir():
                continue
            images = sorted(
                p for p in folder.iterdir()
                if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp", ".heic"}
            )
            if not images:
                continue

            logger.info("Processing %s: %d images", category, len(images))
            for img_path in tqdm(images, desc=category):
                item_id = img_path.stem
                if item_id in existing_ids:
                    logger.info("  Skipping %s (already processed)", item_id)
                    continue
                try:
                    entry = self.process_image(str(img_path), category=category, item_id=item_id)
                    processed.append(entry)
                except Exception as exc:
                    logger.warning("  Failed %s: %s", item_id, exc)

        inv = self._load_inventory()
        logger.info("Wardrobe inventory: %d items total", len(inv))
        return inv

    def _load_inventory(self) -> list:
        if self.inv_path.exists():
            with open(self.inv_path, "r") as f:
                return json.load(f)
        return []

    def _upsert(self, entry: Dict[str, Any]):
        inventory = self._load_inventory()
        ids = {e["item_id"] for e in inventory}
        if entry["item_id"] in ids:
            inventory = [e if e["item_id"] != entry["item_id"] else entry for e in inventory]
        else:
            inventory.append(entry)
        with open(self.inv_path, "w") as f:
            json.dump(inventory, f, indent=2)


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Svibe Data Preparation Pipeline")
    parser.add_argument(
        "mode", choices=["polyvore", "wardrobe"],
        help="polyvore = training data, wardrobe = user photos",
    )
    parser.add_argument(
        "--max-items", type=int, default=None,
        help="Limit items to process (default: all)",
    )
    parser.add_argument(
        "--data-dir", type=str, default=None,
        help="Input directory",
    )
    parser.add_argument(
        "--output-dir", type=str, default=None,
        help="Output directory (wardrobe mode)",
    )
    args = parser.parse_args()

    if args.mode == "polyvore":
        data_dir = args.data_dir or "data/polyvore_disjoint"
        PolyvorePipeline(data_dir=data_dir).run(max_items=args.max_items)
    elif args.mode == "wardrobe":
        data_dir = args.data_dir or "data/demo_wardrobe"
        output_dir = args.output_dir or "data/user_wardrobe"
        wp = WardrobeProcessor(data_dir=data_dir, output_dir=output_dir)
        wp.process_all()
