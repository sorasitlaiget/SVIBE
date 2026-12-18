"""
Svibe Layer 5 — Feedback Loop
==============================
Closed-loop preference engine for multi-slot outfits: persists swipe actions,
wear confirmations, and timestamped interaction logs.
"""

import os
import json
from datetime import datetime
from typing import Dict, Any, List, Optional


def record_feedback(
    outfit_slots: Dict[str, str],
    action: str = "select",
    db_path: str = "data/user_database.json",
) -> Dict[str, Any]:
    """
    Persist user feedback for a multi-slot outfit.

    Parameters
    ----------
    outfit_slots : ``{slot_name: item_id}`` e.g. {"top": "T01", "shoes": "S03"}
    action       : "like" / "select" / "wear_confirm" / "skip"
    db_path      : Path to user database JSON
    """
    if not os.path.exists(db_path):
        raise FileNotFoundError(f"Database file not found: {db_path}")

    with open(db_path, "r", encoding="utf-8") as f:
        db: Dict[str, Any] = json.load(f)

    swipe_history = db.setdefault("swipe_history", {})
    wear_history = db.setdefault("wear_history", {})
    interaction_logs = db.setdefault("interaction_logs", [])

    today = datetime.now().strftime("%Y-%m-%d")
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")

    item_ids = list(outfit_slots.values())
    item_stats = {}

    for item_id in item_ids:
        if item_id not in swipe_history:
            swipe_history[item_id] = {"likes": 0, "skips": 0}

        if action in ("like", "select", "wear_confirm"):
            swipe_history[item_id]["likes"] += 1
        elif action == "skip":
            swipe_history[item_id]["skips"] += 1

        if action in ("select", "wear_confirm"):
            if item_id not in wear_history:
                wear_history[item_id] = {"wear_count": 0, "dates": []}
            wear_history[item_id]["last_worn"] = today
            wear_history[item_id]["wear_count"] += 1
            wear_history[item_id]["dates"].append(today)
            wear_history[item_id]["dates"] = wear_history[item_id]["dates"][-30:]

        item_stats[item_id] = swipe_history[item_id].copy()

    interaction_logs.append({
        "timestamp": timestamp,
        "slots": outfit_slots,
        "action": action,
    })

    with open(db_path, "w", encoding="utf-8") as f:
        json.dump(db, f, indent=4, ensure_ascii=False)

    return {
        "status": "success",
        "action": action,
        "slots": outfit_slots,
        "item_stats": item_stats,
    }


# Backward-compatible wrapper
def record_user_feedback(
    top_id: str,
    bottom_id: str,
    action: str = "select",
    db_path: str = "data/user_database.json",
) -> Dict[str, Any]:
    slots = {"top": top_id, "bottom": bottom_id}
    result = record_feedback(slots, action, db_path)
    return {
        "status": result["status"],
        "action": action,
        "top_id": top_id,
        "bottom_id": bottom_id,
        "top_stats": result["item_stats"].get(top_id, {}),
        "bottom_stats": result["item_stats"].get(bottom_id, {}),
    }


def get_wear_history(db_path: str = "data/user_database.json") -> Dict[str, Any]:
    if not os.path.exists(db_path):
        return {}
    with open(db_path, "r") as f:
        db = json.load(f)
    return db.get("wear_history", {})


def initialize_user_database(db_path: str = "data/user_database.json") -> None:
    db = {
        "user_profile": {
            "user_id": "usr_001",
            "personal_color": "Winter",
            "body_shape": "Rectangle",
            "primary_style": "Smart-Casual",
        },
        "swipe_history": {},
        "wear_history": {},
        "interaction_logs": [],
    }
    os.makedirs(os.path.dirname(db_path) or ".", exist_ok=True)
    with open(db_path, "w", encoding="utf-8") as f:
        json.dump(db, f, indent=4, ensure_ascii=False)
    print(f"[SUCCESS] User database initialised at: {db_path}")


if __name__ == "__main__":
    import tempfile

    print("[INFO] Smoke test — Layer 5: Feedback (multi-slot)")

    mock_db = {
        "user_profile": {"personal_color": "Winter"},
        "swipe_history": {"T01": {"likes": 2, "skips": 1}, "B01": {"likes": 3, "skips": 0}},
        "wear_history": {},
        "interaction_logs": [],
    }

    with tempfile.NamedTemporaryFile("w+", delete=False, suffix=".json") as tmp:
        json.dump(mock_db, tmp)
        tmp_path = tmp.name

    try:
        res = record_feedback(
            {"top": "T01", "bottom": "B01", "shoes": "S01"},
            action="select", db_path=tmp_path,
        )
        assert res["item_stats"]["T01"]["likes"] == 3
        assert res["item_stats"]["B01"]["likes"] == 4
        assert res["item_stats"]["S01"]["likes"] == 1

        res2 = record_feedback(
            {"top": "T01", "bottom": "B01"},
            action="skip", db_path=tmp_path,
        )
        assert res2["item_stats"]["T01"]["skips"] == 2

        with open(tmp_path, "r") as f:
            db = json.load(f)
        assert len(db["interaction_logs"]) == 2
        assert db["wear_history"]["T01"]["wear_count"] == 1
        assert db["wear_history"]["S01"]["wear_count"] == 1
        assert "slots" in db["interaction_logs"][0]

        # Test backward-compatible wrapper
        res3 = record_user_feedback("T01", "B01", action="like", db_path=tmp_path)
        assert res3["top_stats"]["likes"] == 4

        print("[SUCCESS] Layer 5 smoke test passed.")
    finally:
        os.remove(tmp_path)
