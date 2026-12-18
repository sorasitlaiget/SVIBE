"""
Svibe — Clothing Attribute Extractor
======================================
Uses OpenCLIP zero-shot classification with fashion-specific prompts
to extract warmth, formality, and sleeve_length from clothing images.

No external API needed — uses our own CLIP model.

Usage::

    python -m Core.attribute_extractor --inventory data/user_wardrobe/inventory.json
"""

import json
import logging
import argparse
from pathlib import Path
from typing import Dict, List, Any

import torch
import torch.nn.functional as F
from PIL import Image

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)


WARMTH_PROMPTS = {
    "light": [
        "a thin lightweight summer garment",
        "a breathable sleeveless top",
        "light fabric clothing for hot weather",
        "a tank top or thin t-shirt",
    ],
    "medium": [
        "a regular weight everyday garment",
        "a standard cotton shirt or pants",
        "medium weight casual clothing",
        "a normal thickness everyday outfit piece",
    ],
    "heavy": [
        "a thick heavy winter coat",
        "a warm insulated jacket or sweater",
        "heavy fabric clothing for cold weather",
        "a wool coat or padded outerwear",
    ],
}

FORMALITY_PROMPTS = {
    "casual": [
        "casual streetwear clothing",
        "a relaxed everyday outfit piece",
        "informal clothing like jeans and t-shirt",
        "casual weekend wear",
    ],
    "smart_casual": [
        "smart casual clothing",
        "a neat polo shirt or chinos",
        "business casual outfit piece",
        "a clean well-fitted everyday garment",
    ],
    "business": [
        "formal business attire",
        "a dress shirt or formal trousers",
        "professional office clothing",
        "corporate formal wear",
    ],
    "formal": [
        "formal evening wear",
        "a suit jacket or formal dress",
        "black tie event clothing",
        "elegant formal attire",
    ],
    "sport": [
        "athletic sportswear",
        "gym workout clothing",
        "running or exercise outfit",
        "sports jersey or athletic shorts",
    ],
}

SLEEVE_PROMPTS = {
    "sleeveless": [
        "a sleeveless top or tank top",
        "clothing with no sleeves",
        "a vest or sleeveless garment",
    ],
    "short_sleeve": [
        "a short sleeve shirt or t-shirt",
        "clothing with short sleeves above the elbow",
        "a polo shirt or short sleeve top",
    ],
    "long_sleeve": [
        "a long sleeve shirt or jacket",
        "clothing with full length sleeves to the wrist",
        "a sweater or long sleeve button-up",
    ],
}

# Categories where sleeve doesn't apply
NO_SLEEVE_CATEGORIES = {"shoes", "bags", "belts", "hats", "jewellery",
                         "sunglasses", "watches", "ties", "scarves", "accessories",
                         "bottoms"}

BOTTOM_TYPE_PROMPTS = {
    "shorts": [
        "short pants above the knee",
        "casual shorts or athletic shorts",
        "bermuda shorts or board shorts",
    ],
    "trousers": [
        "long pants or trousers below the knee",
        "full length jeans or dress pants",
        "long formal trousers or chinos",
    ],
}

SHOE_TYPE_PROMPTS = {
    "sandals": [
        "open toe sandals or flip flops",
        "casual slides or beach sandals",
        "open shoes with straps",
    ],
    "closed": [
        "closed toe shoes or sneakers",
        "leather dress shoes or boots",
        "formal closed shoes or running shoes",
    ],
}

FORMALITY_CAP = {
    "shorts": "casual",
    "sandals": "casual",
}

FORMALITY_RANK = ["casual", "smart_casual", "sport", "business", "formal"]


def _load_clip():
    import open_clip
    model, _, preprocess = open_clip.create_model_and_transforms(
        "ViT-B-32", pretrained="laion2b_s34b_b79k",
    )
    tokenizer = open_clip.get_tokenizer("ViT-B-32")
    device = torch.device("mps" if torch.backends.mps.is_available()
                          else "cuda" if torch.cuda.is_available() else "cpu")
    model = model.to(device).eval()
    return model, preprocess, tokenizer, device


def _classify(model, preprocess, tokenizer, device,
              image_path: str, prompts: Dict[str, List[str]]) -> Dict[str, Any]:
    """Zero-shot classify an image against prompt groups."""
    img = preprocess(Image.open(image_path).convert("RGB")).unsqueeze(0).to(device)

    all_labels = []
    all_texts = []
    for label, texts in prompts.items():
        for t in texts:
            all_labels.append(label)
            all_texts.append(t)

    tokens = tokenizer(all_texts).to(device)

    with torch.no_grad():
        img_feat = model.encode_image(img)
        txt_feat = model.encode_text(tokens)
        img_feat = F.normalize(img_feat, dim=-1)
        txt_feat = F.normalize(txt_feat, dim=-1)
        sims = (img_feat @ txt_feat.T).squeeze(0)

    label_scores = {}
    for label in prompts:
        indices = [i for i, l in enumerate(all_labels) if l == label]
        label_scores[label] = sims[indices].mean().item()

    temp = 100.0
    logits = torch.tensor(list(label_scores.values())) * temp
    probs = F.softmax(logits, dim=0)

    result = {}
    for i, label in enumerate(label_scores):
        result[label] = round(probs[i].item(), 4)

    best = max(result, key=result.get)
    return {"label": best, "confidence": round(result[best], 4), "scores": result}


def extract_attributes(image_path: str, category: str,
                        model, preprocess, tokenizer, device) -> Dict[str, Any]:
    """Extract warmth, formality, and sleeve_length for one item."""
    warmth = _classify(model, preprocess, tokenizer, device, image_path, WARMTH_PROMPTS)
    formality = _classify(model, preprocess, tokenizer, device, image_path, FORMALITY_PROMPTS)

    cat_lower = category.lower()
    sub_type = None

    if cat_lower == "bottoms":
        bt = _classify(model, preprocess, tokenizer, device, image_path, BOTTOM_TYPE_PROMPTS)
        sub_type = bt["label"]
    elif cat_lower == "shoes":
        st = _classify(model, preprocess, tokenizer, device, image_path, SHOE_TYPE_PROMPTS)
        sub_type = st["label"]

    if sub_type and sub_type in FORMALITY_CAP:
        cap = FORMALITY_CAP[sub_type]
        cap_rank = FORMALITY_RANK.index(cap) if cap in FORMALITY_RANK else 0
        cur_rank = FORMALITY_RANK.index(formality["label"]) if formality["label"] in FORMALITY_RANK else 0
        if cur_rank > cap_rank:
            formality["label"] = cap
            formality["capped_by"] = sub_type

    if cat_lower in NO_SLEEVE_CATEGORIES:
        sleeve = {"label": "n/a", "confidence": 1.0, "scores": {}}
    else:
        sleeve = _classify(model, preprocess, tokenizer, device, image_path, SLEEVE_PROMPTS)

    result = {
        "warmth": warmth,
        "formality": formality,
        "sleeve_length": sleeve,
    }
    if sub_type:
        result["sub_type"] = sub_type
    return result


def update_inventory(inventory_path: str, dry_run: bool = False) -> None:
    """Re-extract attributes for all items in inventory."""
    with open(inventory_path) as f:
        items = json.load(f)

    logger.info("Loading CLIP model for attribute extraction…")
    model, preprocess, tokenizer, device = _load_clip()

    updated = 0
    for i, item in enumerate(items):
        img = item.get("image_path", "")
        if not img or not Path(img).exists():
            logger.warning("Skipping %s — no image", item.get("item_id", "?"))
            continue

        cat = item.get("category", "")
        attrs = extract_attributes(img, cat, model, preprocess, tokenizer, device)
        item["attributes"] = attrs
        updated += 1

        w = attrs["warmth"]["label"]
        f_label = attrs["formality"]["label"]
        s = attrs["sleeve_length"]["label"]
        wc = attrs["warmth"]["confidence"]
        fc = attrs["formality"]["confidence"]

        logger.info("  [%d/%d] %s (%s) → warmth=%s(%.0f%%) formality=%s(%.0f%%) sleeve=%s",
                     i + 1, len(items), item["item_id"], cat,
                     w, wc * 100, f_label, fc * 100, s)

    if not dry_run:
        with open(inventory_path, "w") as f:
            json.dump(items, f, indent=2, ensure_ascii=False)
        logger.info("Updated %d items → %s", updated, inventory_path)
    else:
        logger.info("Dry run — %d items would be updated", updated)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Extract clothing attributes via CLIP")
    parser.add_argument("--inventory", default="data/user_wardrobe/inventory.json")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    update_inventory(args.inventory, dry_run=args.dry_run)
