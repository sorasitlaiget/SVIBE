"""
Svibe — Personal Color Analysis
================================
Analyzes a selfie to determine the user's seasonal color palette
(Spring / Summer / Autumn / Winter) based on skin undertone analysis.

Flow (matches Figma screens 30-32):
    1. User uploads selfie or takes photo
    2. Detect face region → extract skin pixels
    3. Analyze skin undertone in CIE-Lab color space
    4. Determine season + best/avoid colors
    5. Save result to user_database.json

Usage::

    from Core.personal_color import analyze_personal_color
    result = analyze_personal_color("selfie.jpg")
"""

import json
import logging
import os
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import cv2
import numpy as np
from PIL import Image

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

SEASON_PALETTES: Dict[str, Dict[str, Any]] = {
    "Spring": {
        "sub_season": "Bright Spring",
        "description": "Light, warm and clear tones bring out your natural glow.",
        "best_colors": [
            {"name": "Coral", "hex": "#FF6F61"},
            {"name": "Peach", "hex": "#FFCBA4"},
            {"name": "Warm Gold", "hex": "#FFD700"},
            {"name": "Turquoise", "hex": "#40E0D0"},
            {"name": "Ivory", "hex": "#FFFFF0"},
            {"name": "Salmon", "hex": "#FA8072"},
            {"name": "Mint", "hex": "#98FF98"},
            {"name": "Aqua", "hex": "#00FFFF"},
        ],
        "avoid_colors": [
            {"name": "Black", "hex": "#000000"},
            {"name": "Cool Grey", "hex": "#808080"},
            {"name": "Burgundy", "hex": "#800020"},
        ],
        "avoid_note": "Dark, heavy or cool muted tones can overpower you.",
        "boost_hues": [(10, 40), (40, 70)],  # warm yellows, oranges
    },
    "Summer": {
        "sub_season": "Soft Summer",
        "description": "Soft, cool and muted tones complement your delicate colouring.",
        "best_colors": [
            {"name": "Dusty Rose", "hex": "#DCAE96"},
            {"name": "Lavender", "hex": "#E6E6FA"},
            {"name": "Soft Blue", "hex": "#6CA6CD"},
            {"name": "Mauve", "hex": "#E0B0FF"},
            {"name": "Powder Pink", "hex": "#FFB6C1"},
            {"name": "Sage", "hex": "#B2AC88"},
            {"name": "Periwinkle", "hex": "#CCCCFF"},
            {"name": "Soft White", "hex": "#FAF0E6"},
        ],
        "avoid_colors": [
            {"name": "Bright Orange", "hex": "#FF4500"},
            {"name": "Warm Gold", "hex": "#FFD700"},
            {"name": "Hot Pink", "hex": "#FF69B4"},
        ],
        "avoid_note": "Bright, warm or saturated colours can clash with your cool softness.",
        "boost_hues": [(200, 260), (280, 330)],  # cool blues, pinks
    },
    "Autumn": {
        "sub_season": "True Autumn",
        "description": "Warm, rich and earthy tones flatter you most.",
        "best_colors": [
            {"name": "Olive", "hex": "#808000"},
            {"name": "Camel", "hex": "#C19A6B"},
            {"name": "Rust", "hex": "#B7410E"},
            {"name": "Mustard", "hex": "#E1AD01"},
            {"name": "Terracotta", "hex": "#E2725B"},
            {"name": "Deep Teal", "hex": "#008080"},
            {"name": "Chocolate", "hex": "#7B3F00"},
            {"name": "Cream", "hex": "#FFFDD0"},
        ],
        "avoid_colors": [
            {"name": "Icy Blue", "hex": "#D6ECEF"},
            {"name": "Cool Grey", "hex": "#808080"},
            {"name": "Fuchsia", "hex": "#FF00FF"},
        ],
        "avoid_note": "Cool, icy tones can wash you out.",
        "boost_hues": [(10, 50), (50, 80)],  # warm earthy tones
    },
    "Winter": {
        "sub_season": "Deep Winter",
        "description": "Bold, cool and high-contrast shades make you shine.",
        "best_colors": [
            {"name": "True Red", "hex": "#FF0000"},
            {"name": "Royal Blue", "hex": "#4169E1"},
            {"name": "Emerald", "hex": "#50C878"},
            {"name": "Pure White", "hex": "#FFFFFF"},
            {"name": "Black", "hex": "#000000"},
            {"name": "Hot Pink", "hex": "#FF69B4"},
            {"name": "Sapphire", "hex": "#0F52BA"},
            {"name": "Silver", "hex": "#C0C0C0"},
        ],
        "avoid_colors": [
            {"name": "Warm Beige", "hex": "#F5F5DC"},
            {"name": "Mustard", "hex": "#E1AD01"},
            {"name": "Warm Orange", "hex": "#FF8C00"},
        ],
        "avoid_note": "Warm, muted or earthy tones can make you look dull.",
        "boost_hues": [(200, 260), (330, 360), (0, 10)],  # cool blues, reds
    },
}


def _detect_face(image: np.ndarray) -> Optional[Tuple[int, int, int, int]]:
    """Detect the largest face using OpenCV FaceDetectorYN or skin heuristic."""
    h, w = image.shape[:2]

    if hasattr(cv2, "FaceDetectorYN"):
        model_path = os.path.join(
            os.path.dirname(__file__), "..", "data", "face_detection_yunet.onnx"
        )
        if os.path.exists(model_path):
            detector = cv2.FaceDetectorYN.create(model_path, "", (w, h))
            _, faces = detector.detect(image)
            if faces is not None and len(faces) > 0:
                largest = max(faces, key=lambda f: f[2] * f[3])
                return (int(largest[0]), int(largest[1]), int(largest[2]), int(largest[3]))

    hsv = cv2.cvtColor(image, cv2.COLOR_BGR2HSV)
    lower_skin = np.array([0, 30, 60], dtype=np.uint8)
    upper_skin = np.array([35, 180, 255], dtype=np.uint8)
    mask = cv2.inRange(hsv, lower_skin, upper_skin)

    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel)
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, kernel)

    contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    if contours:
        largest_contour = max(contours, key=cv2.contourArea)
        area = cv2.contourArea(largest_contour)
        if area > (w * h * 0.01):
            x, y, cw, ch = cv2.boundingRect(largest_contour)
            return (x, y, cw, ch)

    return None


def _extract_skin_pixels(
    image: np.ndarray, face_rect: Tuple[int, int, int, int]
) -> np.ndarray:
    """Extract skin-tone pixels from the cheek regions of the detected face."""
    x, y, w, h = face_rect

    regions = [
        (x + int(w * 0.15), y + int(h * 0.45), int(w * 0.25), int(h * 0.2)),  # left cheek
        (x + int(w * 0.60), y + int(h * 0.45), int(w * 0.25), int(h * 0.2)),  # right cheek
        (x + int(w * 0.30), y + int(h * 0.30), int(w * 0.40), int(h * 0.15)),  # forehead center
    ]

    all_pixels = []
    for rx, ry, rw, rh in regions:
        ry = max(0, ry)
        rx = max(0, rx)
        roi = image[ry : ry + rh, rx : rx + rw]
        if roi.size == 0:
            continue

        hsv_roi = cv2.cvtColor(roi, cv2.COLOR_BGR2HSV)
        lower_skin = np.array([0, 20, 70], dtype=np.uint8)
        upper_skin = np.array([35, 255, 255], dtype=np.uint8)
        mask = cv2.inRange(hsv_roi, lower_skin, upper_skin)

        skin_px = roi[mask > 0]
        if len(skin_px) > 0:
            all_pixels.append(skin_px)

    if not all_pixels:
        cx, cy = x + w // 2, y + int(h * 0.5)
        sample_size = max(w // 6, 10)
        fallback = image[
            cy - sample_size : cy + sample_size,
            cx - sample_size : cx + sample_size,
        ]
        return fallback.reshape(-1, 3)

    return np.vstack(all_pixels)


def _analyze_undertone(skin_pixels: np.ndarray) -> Dict[str, Any]:
    """
    Analyze skin undertone using CIE-Lab color space.

    In Lab:
      - a* > 0 = reddish (warm)      a* < 0 = greenish (cool)
      - b* > 0 = yellowish (warm)     b* < 0 = bluish (cool)

    Warm skins tend to have higher a* and b* values.
    """
    skin_rgb = cv2.cvtColor(
        skin_pixels.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_BGR2Lab
    )
    lab_pixels = skin_rgb.reshape(-1, 3).astype(np.float32)

    L_mean = np.mean(lab_pixels[:, 0])
    a_mean = np.mean(lab_pixels[:, 1]) - 128  # OpenCV Lab: a,b are 0-255, center=128
    b_mean = np.mean(lab_pixels[:, 2]) - 128

    warmth_score = (a_mean * 0.5 + b_mean * 0.5)

    is_warm = warmth_score > 2.0
    is_light = L_mean > 160  # L in OpenCV is 0-255

    skin_bgr_mean = np.mean(skin_pixels, axis=0).astype(int)
    skin_rgb_mean = [int(skin_bgr_mean[2]), int(skin_bgr_mean[1]), int(skin_bgr_mean[0])]

    return {
        "L": float(L_mean),
        "a": float(a_mean),
        "b": float(b_mean),
        "warmth_score": float(warmth_score),
        "is_warm": is_warm,
        "is_light": is_light,
        "skin_rgb": skin_rgb_mean,
    }


def _determine_season(undertone: Dict[str, Any]) -> str:
    """Map undertone analysis to a color season."""
    warm = undertone["is_warm"]
    light = undertone["is_light"]

    if warm and light:
        return "Spring"
    elif warm and not light:
        return "Autumn"
    elif not warm and light:
        return "Summer"
    else:
        return "Winter"


def analyze_personal_color(
    image_path: str,
) -> Dict[str, Any]:
    """
    Analyze a selfie to determine the user's personal color season.

    Returns:
        {
            "season": "Autumn",
            "sub_season": "True Autumn",
            "description": "...",
            "best_colors": [...],
            "avoid_colors": [...],
            "avoid_note": "...",
            "skin_analysis": {
                "undertone": "warm" | "cool",
                "depth": "light" | "deep",
                "skin_rgb": [R, G, B],
                "warmth_score": float,
                "confidence": float,
            },
        }
    """
    logger.info("Analyzing personal color from: %s", image_path)

    img = cv2.imread(image_path)
    if img is None:
        raise ValueError(f"Cannot read image: {image_path}")

    max_dim = 1024
    h, w = img.shape[:2]
    if max(h, w) > max_dim:
        scale = max_dim / max(h, w)
        img = cv2.resize(img, (int(w * scale), int(h * scale)))

    face_rect = _detect_face(img)
    if face_rect is None:
        logger.warning("No face detected — using center crop for skin analysis.")
        ch, cw = img.shape[:2]
        cx, cy = cw // 2, ch // 2
        size = min(cw, ch) // 3
        face_rect = (cx - size, cy - size, size * 2, size * 2)

    logger.info("Face detected at: x=%d, y=%d, w=%d, h=%d", *face_rect)

    skin_pixels = _extract_skin_pixels(img, face_rect)
    logger.info("Extracted %d skin pixels", len(skin_pixels))

    if len(skin_pixels) < 50:
        logger.warning("Very few skin pixels (%d) — results may be less accurate.", len(skin_pixels))

    undertone = _analyze_undertone(skin_pixels)
    season = _determine_season(undertone)
    palette = SEASON_PALETTES[season]

    warmth_abs = abs(undertone["warmth_score"])
    confidence = min(0.95, 0.5 + warmth_abs * 0.03)

    result = {
        "season": season,
        "sub_season": palette["sub_season"],
        "description": palette["description"],
        "best_colors": palette["best_colors"],
        "avoid_colors": palette["avoid_colors"],
        "avoid_note": palette["avoid_note"],
        "skin_analysis": {
            "undertone": "warm" if undertone["is_warm"] else "cool",
            "depth": "light" if undertone["is_light"] else "deep",
            "skin_rgb": undertone["skin_rgb"],
            "warmth_score": round(undertone["warmth_score"], 2),
            "confidence": round(confidence, 2),
        },
    }

    result["selfie_path"] = image_path

    logger.info(
        "Result: %s (%s) — %s undertone, %s depth, confidence=%.0f%%",
        season,
        palette["sub_season"],
        result["skin_analysis"]["undertone"],
        result["skin_analysis"]["depth"],
        confidence * 100,
    )

    return result


def save_personal_color(
    result: Dict[str, Any],
    db_path: str = "data/user_database.json",
) -> None:
    """Save personal color result to user database."""
    if os.path.exists(db_path):
        with open(db_path, "r") as f:
            db = json.load(f)
    else:
        db = {}

    profile = db.setdefault("user_profile", {})
    profile["personal_color"] = result["season"]
    profile["personal_color_detail"] = {
        "sub_season": result["sub_season"],
        "best_colors": result["best_colors"],
        "avoid_colors": result["avoid_colors"],
        "skin_analysis": result["skin_analysis"],
        "selfie_path": result.get("selfie_path", ""),
    }

    with open(db_path, "w") as f:
        json.dump(db, f, indent=2, ensure_ascii=False)

    logger.info("Personal color saved to %s: %s", db_path, result["season"])


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="Svibe Personal Color Analysis")
    parser.add_argument("image", help="Path to selfie image")
    parser.add_argument("--db", default="data/user_database.json", help="User DB path")
    parser.add_argument("--save", action="store_true", help="Save result to user DB")
    args = parser.parse_args()

    result = analyze_personal_color(args.image)

    print(f"\n{'='*50}")
    print(f"  You're a {result['sub_season']}!")
    print(f"{'='*50}")
    print(f"\n  {result['description']}")
    print(f"\n  Undertone: {result['skin_analysis']['undertone']}")
    print(f"  Depth:     {result['skin_analysis']['depth']}")
    print(f"  Confidence: {result['skin_analysis']['confidence']*100:.0f}%")
    print(f"\n  BEST COLORS:")
    for c in result["best_colors"]:
        print(f"    ■ {c['name']:15s} {c['hex']}")
    print(f"\n  AVOID:")
    for c in result["avoid_colors"]:
        print(f"    ■ {c['name']:15s} {c['hex']}")
    print(f"    {result['avoid_note']}")
    print(f"\n{'='*50}\n")

    if args.save:
        save_personal_color(result, args.db)
