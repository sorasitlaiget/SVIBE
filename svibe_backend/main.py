"""
Svibe Backend — FastAPI
========================
REST API wrapping the 5-layer recommendation engine.

Endpoints:
    POST /api/v1/recommend     — Get outfit recommendations
    POST /api/v1/process-image — Remove bg, extract colors & attributes, compute embedding
    POST /api/v1/feedback      — Record swipe feedback (like/skip/wear)
    GET  /api/v1/health        — Health check

Run locally:
    uvicorn main:app --reload --port 8000
"""

import os
import sys
import json
import logging
from pathlib import Path
from typing import Optional

from fastapi import FastAPI, UploadFile, File, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

# Add PoC to path so we can import Core modules
POC_DIR = Path(__file__).parent.parent / "Svibe_PoC"
sys.path.insert(0, str(POC_DIR))

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

app = FastAPI(title="Svibe API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ---------- Global State ----------
_model = None
_clip_model = None
_clip_preprocess = None
_clip_tokenizer = None
_clip_device = None

DATA_DIR = POC_DIR / "data"
INVENTORY_PATH = str(DATA_DIR / "user_wardrobe" / "inventory.json")
DB_PATH = str(DATA_DIR / "user_database.json")
CHECKPOINT_PATH = None

for p in [
    DATA_DIR / "user_wardrobe" / "compatibility_model.pth",
    DATA_DIR / "polyvore_disjoint_full" / "compatibility_model.pth",
    DATA_DIR / "polyvore_disjoint" / "compatibility_model.pth",
]:
    if p.exists():
        CHECKPOINT_PATH = str(p)
        break


def get_model():
    global _model
    if _model is None:
        from Core.layer1_vision import load_model
        logger.info("Loading compatibility model from %s", CHECKPOINT_PATH)
        _model = load_model(CHECKPOINT_PATH)
        logger.info("Model loaded.")
    return _model


def get_clip():
    global _clip_model, _clip_preprocess, _clip_tokenizer, _clip_device
    if _clip_model is None:
        from Core.attribute_extractor import _load_clip
        logger.info("Loading CLIP for attribute extraction...")
        _clip_model, _clip_preprocess, _clip_tokenizer, _clip_device = _load_clip()
        logger.info("CLIP loaded on %s", _clip_device)
    return _clip_model, _clip_preprocess, _clip_tokenizer, _clip_device


# ---------- Request/Response Models ----------

class RecommendRequest(BaseModel):
    user_id: str
    weather: str = "auto"
    occasion: str = "casual"
    top_k: int = 3
    max_candidates: int = 50
    calendar_events: Optional[list] = None


class FeedbackRequest(BaseModel):
    user_id: str
    outfit_slots: dict
    action: str  # "like", "skip", "wear_confirm"


class HealthResponse(BaseModel):
    status: str
    model_loaded: bool
    inventory_items: int


# ---------- Endpoints ----------

@app.get("/api/v1/health", response_model=HealthResponse)
async def health():
    item_count = 0
    if os.path.exists(INVENTORY_PATH):
        with open(INVENTORY_PATH) as f:
            item_count = len(json.load(f))

    return HealthResponse(
        status="ok",
        model_loaded=_model is not None,
        inventory_items=item_count,
    )


@app.post("/api/v1/recommend")
async def recommend_outfits(req: RecommendRequest):
    from Core.recommend import recommend

    model = get_model()

    results = recommend(
        inventory_path=INVENTORY_PATH,
        db_path=DB_PATH,
        checkpoint_path=CHECKPOINT_PATH,
        weather=req.weather,
        occasion=req.occasion,
        calendar_events=req.calendar_events,
        top_k=req.top_k,
        max_candidates=req.max_candidates,
        model=model,
    )

    outfits = []
    for r in results:
        outfits.append({
            "slots": r["slots"],
            "num_pieces": r["num_pieces"],
            "scores": {
                "base": round(r["base_score"], 1),
                "preference": round(r["l2_score"], 1),
                "context": round(r["l3_score"], 1),
                "final": round(r["raw_score"], 1),
            },
            "notes": _to_list(r.get("l2_notes", [])) + _to_list(r.get("l3_notes", [])),
        })

    return {"outfits": outfits, "count": len(outfits)}


@app.post("/api/v1/process-image")
async def process_image(
    image: UploadFile = File(...),
    category: str = "tops",
):
    """
    Full image processing pipeline:
    1. Remove background (rembg)
    2. Extract dominant colors
    3. Extract attributes (CLIP zero-shot)
    4. Compute compatibility embedding
    """
    import tempfile
    import torch
    import numpy as np
    from PIL import Image as PILImage
    from rembg import remove as rembg_remove

    contents = await image.read()

    # 1. Remove background
    nobg_bytes = rembg_remove(contents)
    img = PILImage.open(__import__("io").BytesIO(nobg_bytes)).convert("RGBA")

    # 2. Extract dominant colors
    colors = _extract_colors(img)

    # 3. Extract attributes
    with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tmp:
        img.save(tmp, format="PNG")
        tmp_path = tmp.name

    try:
        from Core.attribute_extractor import extract_attributes
        clip_model, preprocess, tokenizer, device = get_clip()
        attributes = extract_attributes(
            tmp_path, category, clip_model, preprocess, tokenizer, device
        )

        # 4. Compute embedding
        model = get_model()
        transform = model.get_preprocess()
        img_rgb = img.convert("RGB")
        img_tensor = transform(img_rgb).unsqueeze(0)
        device_model = next(model.parameters()).device
        img_tensor = img_tensor.to(device_model)
        model.eval()
        with torch.no_grad():
            embedding = model(img_tensor).cpu().squeeze(0).tolist()
    finally:
        os.unlink(tmp_path)

    # Convert nobg image to base64 for response
    import base64
    nobg_b64 = base64.b64encode(nobg_bytes).decode("utf-8")

    return {
        "nobg_image_base64": nobg_b64,
        "colors": colors,
        "attributes": {
            "warmth": attributes["warmth"]["label"],
            "warmth_confidence": attributes["warmth"]["confidence"],
            "formality": attributes["formality"]["label"],
            "formality_confidence": attributes["formality"]["confidence"],
            "sleeve_length": attributes["sleeve_length"]["label"],
            "sub_type": attributes.get("sub_type"),
        },
        "embedding": embedding,
    }


@app.post("/api/v1/feedback")
async def record_feedback_endpoint(req: FeedbackRequest):
    from Core.layer5_feedback import record_feedback

    result = record_feedback(
        slot_ids=req.outfit_slots,
        action=req.action,
        db_path=DB_PATH,
    )

    return {"status": "recorded", "action": req.action}


# ---------- Helpers ----------

def _to_list(val) -> list:
    if isinstance(val, list):
        return val
    if isinstance(val, str) and val:
        return [val]
    return []


def _extract_colors(img, n_colors: int = 5) -> list:
    """Extract dominant colors from an RGBA image."""
    import numpy as np

    arr = np.array(img.convert("RGBA"))
    mask = arr[:, :, 3] > 128
    pixels = arr[mask][:, :3]

    if len(pixels) == 0:
        return []

    from collections import Counter
    quantized = (pixels // 32) * 32 + 16
    tuples = [tuple(p) for p in quantized]
    counts = Counter(tuples)
    top = counts.most_common(n_colors)

    colors = []
    for (r, g, b), count in top:
        hex_color = f"#{r:02x}{g:02x}{b:02x}"
        colors.append({
            "hex": hex_color,
            "rgb": [int(r), int(g), int(b)],
            "percentage": round(count / len(pixels) * 100, 1),
        })

    return colors


@app.post("/api/v1/analyze-color")
async def analyze_personal_color(image: UploadFile = File(...)):
    """
    Analyze a selfie to determine personal color season.
    Uses CLIP zero-shot to classify skin undertone (warm/cool) and
    contrast level to map to one of 4 seasons.
    """
    import numpy as np
    from PIL import Image as PILImage
    import io

    contents = await image.read()
    img = PILImage.open(io.BytesIO(contents)).convert("RGB")

    clip_model, preprocess, tokenizer, device = get_clip()
    import torch

    img_tensor = preprocess(img).unsqueeze(0).to(device)

    undertone_labels = [
        "a person with warm golden yellow undertone skin",
        "a person with cool pink blue undertone skin",
        "a person with neutral undertone skin",
    ]
    contrast_labels = [
        "a person with high contrast between hair skin and eyes",
        "a person with low contrast muted soft coloring",
    ]
    depth_labels = [
        "a person with light fair pale coloring",
        "a person with deep dark rich coloring",
        "a person with medium coloring",
    ]

    def classify(labels):
        tokens = tokenizer(labels).to(device)
        with torch.no_grad():
            img_feat = clip_model.encode_image(img_tensor)
            txt_feat = clip_model.encode_text(tokens)
            img_feat = img_feat / img_feat.norm(dim=-1, keepdim=True)
            txt_feat = txt_feat / txt_feat.norm(dim=-1, keepdim=True)
            sims = (img_feat @ txt_feat.T).squeeze(0)
            probs = sims.softmax(dim=0).cpu().numpy()
        return probs

    ut_probs = classify(undertone_labels)
    ct_probs = classify(contrast_labels)
    dp_probs = classify(depth_labels)

    warm = float(ut_probs[0])
    cool = float(ut_probs[1])
    high_contrast = float(ct_probs[0])
    light = float(dp_probs[0])
    deep = float(dp_probs[1])

    if warm > cool:
        season = "True Autumn" if high_contrast < 0.5 else "True Spring"
    else:
        season = "True Winter" if high_contrast > 0.5 else "True Summer"

    confidence = max(warm, cool) * 0.6 + max(high_contrast, 1 - high_contrast) * 0.4

    season_palettes = {
        "True Spring": {
            "colors": ["#FFD700", "#FF6B35", "#7CB342", "#4FC3F7", "#FF8A65", "#AED581"],
            "description": "Bright, warm, and clear — your best colors pop with energy.",
            "tips": ["Clear warm tones like coral and golden yellow", "Light warm greens and turquoise", "Avoid dark muted earthy tones"],
        },
        "True Summer": {
            "colors": ["#90CAF9", "#CE93D8", "#B0BEC5", "#80CBC4", "#F48FB1", "#E6EE9C"],
            "description": "Soft, cool, and muted — gentle tones that never overpower you.",
            "tips": ["Soft pastels like lavender, powder blue, rose", "Cool muted tones", "Avoid harsh bright or warm earthy colors"],
        },
        "True Autumn": {
            "colors": ["#6B7A3B", "#C2996B", "#B5472E", "#D4A117", "#C7633D", "#1F706B"],
            "description": "Warm, rich and earthy tones flatter you most.",
            "tips": ["Earthy tones like olive, camel, and rust", "Warm metallics — gold over silver", "Avoid cool pastels and icy blues"],
        },
        "True Winter": {
            "colors": ["#1A237E", "#B71C1C", "#FFFFFF", "#000000", "#4A148C", "#006064"],
            "description": "Bold, cool, and high-contrast — you wear drama well.",
            "tips": ["Pure white, true black, jewel tones", "Cool high-contrast combos", "Avoid warm muted or dusty colors"],
        },
    }

    palette = season_palettes[season]

    return {
        "season": season,
        "confidence": round(confidence, 2),
        "undertone": "warm" if warm > cool else "cool",
        "contrast": "high" if high_contrast > 0.5 else "low",
        "colors": palette["colors"],
        "description": palette["description"],
        "tips": palette["tips"],
        "scores": {
            "warm": round(warm, 3),
            "cool": round(cool, 3),
            "high_contrast": round(high_contrast, 3),
            "light": round(light, 3),
            "deep": round(deep, 3),
        },
    }


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
