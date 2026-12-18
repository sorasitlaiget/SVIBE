"""
Svibe Layer 2 — Personalisation & Preference
==============================================
Adjusts the Layer-1 visual score with two signals applied to ALL items
in a multi-slot outfit:

1. **Personal Color Season** — evaluates each item's K-means dominant colours
   against the user's seasonal palette (Spring / Summer / Autumn / Winter).
2. **Swipe History** — raises or lowers an item's score based on its
   cumulative like-to-skip ratio.
"""

import colorsys
from typing import Dict, Any, List, Tuple

SEASON_PROFILES: Dict[str, Dict[str, Any]] = {
    "Spring": {
        "warm": True,
        "preferred_hues": [(30, 80)],
        "neutral_boost": 0.3,
        "boost": 6.0,
        "penalty": -6.0,
    },
    "Summer": {
        "warm": False,
        "preferred_hues": [(180, 300)],
        "neutral_boost": 0.3,
        "boost": 6.0,
        "penalty": -6.0,
    },
    "Autumn": {
        "warm": True,
        "preferred_hues": [(10, 50), (330, 360)],
        "neutral_boost": 0.3,
        "boost": 6.0,
        "penalty": -6.0,
    },
    "Winter": {
        "warm": False,
        "preferred_hues": [(200, 320)],
        "neutral_boost": 0.4,
        "boost": 8.0,
        "penalty": -8.0,
    },
}


def _rgb_to_hsv(r: int, g: int, b: int) -> Tuple[float, float, float]:
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    return h * 360.0, s, v


def _score_colour_for_season(rgb: List[int], season: str) -> float:
    profile = SEASON_PROFILES.get(season, SEASON_PROFILES["Winter"])
    h, s, v = _rgb_to_hsv(*rgb[:3])

    if s < 0.10:
        return profile["boost"] * profile["neutral_boost"]

    hue_match = any(lo <= h <= hi for lo, hi in profile["preferred_hues"])
    if hue_match:
        return profile["boost"]

    is_warm = (0 <= h <= 70) or (330 <= h <= 360)
    if profile["warm"] and not is_warm:
        return profile["penalty"] * 0.5
    if not profile["warm"] and is_warm and s > 0.25:
        return profile["penalty"]

    return 0.0


def evaluate_personal_color(
    dominant_colors: List[List[int]],
    season: str = "Winter",
) -> float:
    if not dominant_colors:
        return 0.0
    weights = [0.5, 0.3, 0.2][: len(dominant_colors)]
    total = sum(
        _score_colour_for_season(c, season) * w
        for c, w in zip(dominant_colors, weights)
    )
    return round(total, 2)


def calculate_swipe_adjustment(
    item_id: str,
    swipe_history: Dict[str, Dict[str, int]],
) -> float:
    stats = swipe_history.get(item_id, {"likes": 0, "skips": 0})
    total = stats["likes"] + stats["skips"]
    if total == 0:
        return 0.0
    ratio = stats["likes"] / total
    return round((ratio - 0.5) * 12.0, 2)


def process_layer2(
    base_score: float,
    outfit_items: Dict[str, Dict[str, Any]],
    user_profile: Dict[str, Any],
    swipe_history: Dict[str, Dict[str, int]],
) -> Dict[str, Any]:
    """
    Multi-slot Layer 2: apply personal colour + swipe across ALL items.

    Parameters
    ----------
    base_score    : Layer 1 visual compatibility score (0-100)
    outfit_items  : ``{slot_name: item_meta}`` e.g. {"top": {...}, "shoes": {...}}
    user_profile  : User profile dict (needs ``personal_color``)
    swipe_history : ``{item_id: {likes, skips}}``
    """
    season = user_profile.get("personal_color", "Winter")

    pc_adj = sum(
        evaluate_personal_color(meta.get("dominant_colors", []), season)
        for meta in outfit_items.values()
    )
    n = len(outfit_items) or 1
    pc_adj = round(pc_adj / n * 2, 2)

    swipe_adj = sum(
        calculate_swipe_adjustment(meta.get("item_id", ""), swipe_history)
        for meta in outfit_items.values()
    )
    swipe_adj = round(swipe_adj / n * 2, 2)

    layer2_score = round(max(0.0, min(100.0, base_score + pc_adj + swipe_adj)), 2)

    return {
        "base_score": base_score,
        "pc_adjustment": pc_adj,
        "swipe_adjustment": swipe_adj,
        "layer2_score": layer2_score,
        "notes": f"Color({pc_adj:+.1f}) | Swipe({swipe_adj:+.2f})",
    }


# Backward-compatible wrapper
def process_layer2_preference(
    base_score: float,
    top_meta: Dict[str, Any],
    bottom_meta: Dict[str, Any],
    user_profile: Dict[str, Any],
    swipe_history: Dict[str, Dict[str, int]],
) -> Dict[str, Any]:
    items = {"top": top_meta, "bottom": bottom_meta}
    result = process_layer2(base_score, items, user_profile, swipe_history)
    result["top_id"] = top_meta.get("item_id", "")
    result["bottom_id"] = bottom_meta.get("item_id", "")
    return result


if __name__ == "__main__":
    print("[INFO] Smoke test — Layer 2: Preference (multi-slot)")

    items = {
        "top": {
            "item_id": "T01",
            "dominant_colors": [[30, 30, 30], [200, 200, 210], [50, 50, 60]],
        },
        "bottom": {
            "item_id": "B01",
            "dominant_colors": [[10, 10, 80], [20, 20, 100], [5, 5, 40]],
        },
        "shoes": {
            "item_id": "S01",
            "dominant_colors": [[20, 20, 20]],
        },
    }
    profile = {"personal_color": "Winter"}
    history = {
        "T01": {"likes": 5, "skips": 1},
        "B01": {"likes": 7, "skips": 0},
        "S01": {"likes": 2, "skips": 3},
    }

    res = process_layer2(73.0, items, profile, history)
    print(f"  Base: {res['base_score']}  PC: {res['pc_adjustment']:+.1f}  "
          f"Swipe: {res['swipe_adjustment']:+.2f}  → L2: {res['layer2_score']}")
    assert 0 <= res["layer2_score"] <= 100
    print("[SUCCESS] Layer 2 smoke test passed.")
