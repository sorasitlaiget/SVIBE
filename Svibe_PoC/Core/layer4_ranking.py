"""
Svibe Layer 4 — Ranking & Wardrobe Heuristics
===============================================
Sustainable wardrobe optimisation for multi-slot outfits:
  - Deadstock Revival : boost items unworn ≥ 45 days
  - Recency Penalty   : suppress items worn within 2–5 days
  - Capsule Diversity  : cap repeated items in the recommendation deck
"""

from datetime import datetime
from typing import List, Dict, Any

DEADSTOCK_THRESHOLD_DAYS = 45
DEADSTOCK_BOOST = 12.0

RECENCY_SEVERE_DAYS = 2
RECENCY_MILD_DAYS = 5
RECENCY_PENALTY_SEVERE = -15.0
RECENCY_PENALTY_MILD = -6.0


def calculate_raw_composite_score(
    base_score: float,
    pc_adjustment: float,
    swipe_adjustment: float,
    weather_delta: float,
    occasion_delta: float,
    calendar_delta: float = 0.0,
    coherence_delta: float = 0.0,
) -> float:
    return round(
        base_score + pc_adjustment + swipe_adjustment
        + weather_delta + occasion_delta + calendar_delta
        + coherence_delta,
        2,
    )


def calculate_deadstock_boost(item_id: str, wear_history: Dict[str, Any]) -> float:
    record = wear_history.get(item_id, {})
    last_worn_str = record.get("last_worn")

    if not last_worn_str:
        return DEADSTOCK_BOOST

    try:
        last_worn = datetime.strptime(last_worn_str, "%Y-%m-%d")
    except (ValueError, TypeError):
        return 0.0

    days_since = (datetime.now() - last_worn).days
    if days_since >= DEADSTOCK_THRESHOLD_DAYS:
        scale = min(days_since / DEADSTOCK_THRESHOLD_DAYS, 2.0)
        return round(DEADSTOCK_BOOST * scale, 2)
    return 0.0


def calculate_recency_penalty(item_id: str, wear_history: Dict[str, Any]) -> float:
    record = wear_history.get(item_id, {})
    last_worn_str = record.get("last_worn")

    if not last_worn_str:
        return 0.0

    try:
        last_worn = datetime.strptime(last_worn_str, "%Y-%m-%d")
    except (ValueError, TypeError):
        return 0.0

    days_since = (datetime.now() - last_worn).days
    if days_since <= RECENCY_SEVERE_DAYS:
        return RECENCY_PENALTY_SEVERE
    if days_since <= RECENCY_MILD_DAYS:
        return RECENCY_PENALTY_MILD
    return 0.0


def _get_all_item_ids(outfit: Dict[str, Any]) -> List[str]:
    slots = outfit.get("slots", {})
    if slots:
        return list(slots.values())
    ids = []
    if outfit.get("top_id"):
        ids.append(outfit["top_id"])
    if outfit.get("bottom_id"):
        ids.append(outfit["bottom_id"])
    return ids


def apply_wardrobe_heuristics(
    candidates: List[Dict[str, Any]],
    wear_history: Dict[str, Any],
) -> List[Dict[str, Any]]:
    for outfit in candidates:
        item_ids = _get_all_item_ids(outfit)
        n = len(item_ids) or 1

        ds_boost = sum(calculate_deadstock_boost(iid, wear_history) for iid in item_ids)
        rp_penalty = sum(calculate_recency_penalty(iid, wear_history) for iid in item_ids)

        ds_boost = round(ds_boost / n * 2, 2)
        rp_penalty = round(rp_penalty / n * 2, 2)

        outfit["deadstock_boost"] = ds_boost
        outfit["recency_penalty"] = rp_penalty
        outfit["raw_score"] = round(outfit["raw_score"] + ds_boost + rp_penalty, 2)

    candidates.sort(key=lambda x: x["raw_score"], reverse=True)
    return candidates


def apply_diversity_filter(
    candidates: List[Dict[str, Any]],
    top_k: int = 3,
    max_repeat: int = 2,
) -> List[Dict[str, Any]]:
    selected: List[Dict[str, Any]] = []
    counts: Dict[str, int] = {}

    for outfit in candidates:
        item_ids = _get_all_item_ids(outfit)

        if all(counts.get(iid, 0) < max_repeat for iid in item_ids):
            selected.append(outfit)
            for iid in item_ids:
                counts[iid] = counts.get(iid, 0) + 1

        if len(selected) == top_k:
            break

    return selected


if __name__ == "__main__":
    from datetime import timedelta

    print("[INFO] Smoke test — Layer 4: Ranking & Heuristics (multi-slot)")

    today = datetime.now()
    wear = {
        "T01": {"last_worn": (today - timedelta(days=1)).strftime("%Y-%m-%d")},
        "B01": {"last_worn": (today - timedelta(days=60)).strftime("%Y-%m-%d")},
        "S01": {"last_worn": (today - timedelta(days=90)).strftime("%Y-%m-%d")},
    }

    candidates = [
        {"slots": {"top": "T01", "bottom": "B01", "shoes": "S01"}, "raw_score": 90.0},
        {"slots": {"top": "T02", "bottom": "B02"}, "raw_score": 85.0},
        {"slots": {"top": "T01", "bottom": "B02", "shoes": "S02"}, "raw_score": 80.0},
        {"slots": {"top": "T02", "bottom": "B01"}, "raw_score": 75.0},
    ]

    ranked = apply_wardrobe_heuristics(candidates, wear)
    for r in ranked:
        ids = _get_all_item_ids(r)
        print(
            f"  {'+'.join(ids)} "
            f"raw={r['raw_score']:.1f}  ds={r['deadstock_boost']:+.1f}  rp={r['recency_penalty']:+.1f}"
        )

    assert any(r.get("recency_penalty", 0) < 0 for r in ranked)
    assert any(r.get("deadstock_boost", 0) > 0 for r in ranked)

    top3 = apply_diversity_filter(ranked, top_k=3, max_repeat=2)
    assert len(top3) <= 3
    print("[SUCCESS] Layer 4 smoke test passed.")
