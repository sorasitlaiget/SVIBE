"""
Svibe — Integration Test Suite
================================
Validates all 5 layers and the end-to-end recommendation pipeline.

Usage::

    python test_integration.py
"""

import os
import sys
import json
import tempfile
import numpy as np
from datetime import datetime, timedelta

PASS = 0
FAIL = 0


def check(name: str, condition: bool, detail: str = ""):
    global PASS, FAIL
    if condition:
        PASS += 1
        print(f"  [PASS] {name}")
    else:
        FAIL += 1
        print(f"  [FAIL] {name} — {detail}")


# =========================================================================
# Layer 2: Personalisation
# =========================================================================
def test_layer2():
    print("\n=== Layer 2: Personalisation ===")
    from Core.layer2_preference import (
        evaluate_personal_color,
        calculate_swipe_adjustment,
        process_layer2_preference,
    )

    # Personal color — Winter should boost cool/neutral, penalise warm
    cool_colors = [[30, 30, 120], [50, 50, 180], [20, 20, 80]]
    warm_colors = [[200, 100, 30], [180, 80, 20], [220, 130, 50]]
    neutral_colors = [[128, 128, 128], [100, 100, 100], [150, 150, 150]]

    cool_score = evaluate_personal_color(cool_colors, "Winter")
    warm_score = evaluate_personal_color(warm_colors, "Winter")
    neutral_score = evaluate_personal_color(neutral_colors, "Winter")

    check("Winter prefers cool over warm", cool_score > warm_score,
          f"cool={cool_score} warm={warm_score}")
    check("Neutral is non-negative for Winter", neutral_score >= 0,
          f"neutral={neutral_score}")
    check("Empty colors returns 0", evaluate_personal_color([], "Winter") == 0.0)

    # Swipe adjustment
    history = {"T01": {"likes": 8, "skips": 2}, "T02": {"likes": 1, "skips": 9}}
    adj1 = calculate_swipe_adjustment("T01", history)
    adj2 = calculate_swipe_adjustment("T02", history)
    adj_new = calculate_swipe_adjustment("NEW", history)

    check("High-like item gets positive adjustment", adj1 > 0, f"adj={adj1}")
    check("High-skip item gets negative adjustment", adj2 < 0, f"adj={adj2}")
    check("Unknown item gets zero adjustment", adj_new == 0.0)

    # Full pipeline
    res = process_layer2_preference(
        base_score=75.0,
        top_meta={"item_id": "T01", "dominant_colors": cool_colors},
        bottom_meta={"item_id": "T02", "dominant_colors": warm_colors},
        user_profile={"personal_color": "Winter"},
        swipe_history=history,
    )
    check("L2 score is bounded [0, 100]", 0 <= res["layer2_score"] <= 100,
          f"score={res['layer2_score']}")
    check("L2 returns required keys",
          all(k in res for k in ["base_score", "pc_adjustment", "swipe_adjustment", "layer2_score"]))


# =========================================================================
# Layer 3: Context
# =========================================================================
def test_layer3():
    print("\n=== Layer 3: Context ===")
    from Core.layer3_context import (
        evaluate_weather_fit,
        evaluate_occasion_fit,
        process_layer3,
        fetch_weather,
    )

    light_top = {"attributes": {"warmth": {"label": "light"}, "formality": {"label": "casual"},
                                 "sleeve_length": {"label": "sleeveless"}}}
    heavy_top = {"attributes": {"warmth": {"label": "heavy"}, "formality": {"label": "formal"},
                                 "sleeve_length": {"label": "long_sleeve"}}}
    light_bot = {"attributes": {"warmth": {"label": "light"}, "formality": {"label": "casual"}}}

    light_outfit = {"top": light_top, "bottom": light_bot}
    heavy_outfit = {"top": heavy_top, "bottom": light_bot}

    hot_light = evaluate_weather_fit(light_outfit, "hot")
    hot_heavy = evaluate_weather_fit(heavy_outfit, "hot")
    check("Light items score better in hot weather", hot_light > hot_heavy,
          f"light={hot_light} heavy={hot_heavy}")

    cold_heavy = evaluate_weather_fit(heavy_outfit, "cold")
    check("Heavy top scores better in cold weather than hot", cold_heavy > hot_heavy,
          f"cold={cold_heavy} hot={hot_heavy}")

    formal_work = evaluate_occasion_fit(heavy_outfit, "work")
    casual_work = evaluate_occasion_fit(light_outfit, "work")
    check("Formal top at work scores differently than casual", formal_work != casual_work)

    sleeveless_formal = evaluate_occasion_fit(light_outfit, "formal_event")
    check("Sleeveless gets penalty at formal event", sleeveless_formal < 0,
          f"score={sleeveless_formal}")

    res = process_layer3(80.0, light_outfit, weather="hot", occasion="casual")
    check("L3 score bounded [0, 100]", 0 <= res["layer3_score"] <= 100)
    check("L3 returns delta keys",
          all(k in res for k in ["weather_delta", "occasion_delta", "calendar_delta"]))

    events = [{"title": "Meeting", "formality": "business"}, {"title": "Lunch", "formality": "casual"}]
    res_cal = process_layer3(80.0, light_outfit, calendar_events=events)
    check("Calendar context adjusts score", res_cal["calendar_delta"] != 0.0)

    weather_info = fetch_weather()
    check("Weather API returns category", weather_info.get("category") in ["hot", "warm", "mild", "cold"])
    check("Weather API returns temp_c", isinstance(weather_info.get("temp_c"), (int, float)))


# =========================================================================
# Layer 4: Ranking
# =========================================================================
def test_layer4():
    print("\n=== Layer 4: Ranking ===")
    from Core.layer4_ranking import (
        calculate_deadstock_boost,
        calculate_recency_penalty,
        apply_wardrobe_heuristics,
        apply_diversity_filter,
    )

    today = datetime.now()
    wear = {
        "OLD": {"last_worn": (today - timedelta(days=60)).strftime("%Y-%m-%d")},
        "RECENT": {"last_worn": (today - timedelta(days=1)).strftime("%Y-%m-%d")},
        "MILD": {"last_worn": (today - timedelta(days=4)).strftime("%Y-%m-%d")},
    }

    # Deadstock
    check("Never-worn gets max boost", calculate_deadstock_boost("NEW", wear) == 12.0)
    check("60-day item gets boost", calculate_deadstock_boost("OLD", wear) > 0)
    check("Recent item gets no boost", calculate_deadstock_boost("RECENT", wear) == 0.0)

    # Recency
    check("Yesterday gets severe penalty", calculate_recency_penalty("RECENT", wear) == -15.0)
    check("4-day gets mild penalty", calculate_recency_penalty("MILD", wear) == -6.0)
    check("Old item gets no penalty", calculate_recency_penalty("OLD", wear) == 0.0)
    check("Unknown item gets no penalty", calculate_recency_penalty("UNKNOWN", wear) == 0.0)

    # Heuristics (multi-slot)
    candidates = [
        {"slots": {"top": "RECENT", "bottom": "OLD"}, "raw_score": 90.0},
        {"slots": {"top": "NEW", "bottom": "NEW"}, "raw_score": 70.0},
    ]
    ranked = apply_wardrobe_heuristics(candidates, wear)
    check("Deadstock items get boosted above recent",
          ranked[0]["slots"]["top"] == "NEW",
          f"top ranked: {ranked[0]['slots']}")

    # Diversity (multi-slot)
    many = [{"slots": {"top": f"T{i}", "bottom": f"B{i}"}, "raw_score": 100.0 - i}
            for i in range(10)]
    top3 = apply_diversity_filter(many, top_k=3)
    check("Diversity filter returns top_k items", len(top3) == 3)


# =========================================================================
# Layer 5: Feedback
# =========================================================================
def test_layer5():
    print("\n=== Layer 5: Feedback ===")
    from Core.layer5_feedback import (
        record_feedback,
        record_user_feedback,
        get_wear_history,
        initialize_user_database,
    )

    with tempfile.NamedTemporaryFile("w", delete=False, suffix=".json") as f:
        tmp_path = f.name
        json.dump({
            "user_profile": {"personal_color": "Winter"},
            "swipe_history": {},
            "wear_history": {},
            "interaction_logs": [],
        }, f)

    try:
        # Multi-slot feedback
        res = record_feedback({"top": "T1", "bottom": "B1", "shoes": "S1"}, "select", tmp_path)
        check("Multi-slot select records all items", len(res["item_stats"]) == 3)
        check("Select increments likes", res["item_stats"]["T1"]["likes"] == 1)

        res = record_feedback({"top": "T1", "bottom": "B1"}, "skip", tmp_path)
        check("Skip increments skips", res["item_stats"]["T1"]["skips"] == 1)

        # Backward-compatible wrapper
        res = record_user_feedback("T1", "B1", "wear_confirm", tmp_path)
        check("Wear confirm increments likes", res["top_stats"]["likes"] == 2)

        wh = get_wear_history(tmp_path)
        check("Wear history tracks last_worn", "last_worn" in wh.get("T1", {}))
        check("Wear history tracks shoes too", "last_worn" in wh.get("S1", {}))
        check("Wear history tracks count", wh.get("T1", {}).get("wear_count", 0) >= 1)

        with open(tmp_path) as f:
            db = json.load(f)
        check("Interaction logs recorded", len(db["interaction_logs"]) == 3)
        check("Multi-slot log has slots key", "slots" in db["interaction_logs"][0])

        init_path = tmp_path + ".init.json"
        initialize_user_database(init_path)
        check("Init creates valid DB", os.path.exists(init_path))
        os.remove(init_path)
    finally:
        os.remove(tmp_path)


# =========================================================================
# Layer 1: Vision (requires model checkpoint)
# =========================================================================
def test_layer1():
    print("\n=== Layer 1: Vision ===")

    model_path = "data/polyvore_disjoint/compatibility_model.pth"
    inv_path = "data/polyvore_disjoint/inventory.json"

    if not os.path.exists(model_path):
        print("  [SKIP] Model checkpoint not found — training may still be running.")
        return

    from Core.layer1_vision import load_model, compute_compatibility

    model = load_model(model_path)
    check("Model loads successfully", model is not None)

    # Find two valid images
    if os.path.exists(inv_path):
        with open(inv_path) as f:
            inv = json.load(f)
        valid = [i for i in inv if os.path.exists(i.get("image_path", ""))]
        if len(valid) >= 2:
            score = compute_compatibility(model, valid[0]["image_path"], valid[1]["image_path"])
            check("Compatibility score is in [0, 100]", 0 <= score <= 100,
                  f"score={score}")
            check("Compatibility returns float", isinstance(score, float))


# =========================================================================
# End-to-End Pipeline
# =========================================================================
def test_e2e():
    print("\n=== End-to-End Pipeline ===")

    model_path = "data/polyvore_disjoint/compatibility_model.pth"
    inv_path = "data/polyvore_disjoint/inventory.json"

    if not os.path.exists(model_path):
        print("  [SKIP] Model checkpoint not found — cannot test E2E.")
        return
    if not os.path.exists(inv_path):
        print("  [SKIP] Inventory not found.")
        return

    # Create temp user DB
    with tempfile.NamedTemporaryFile("w", delete=False, suffix=".json") as f:
        tmp_db = f.name
        json.dump({
            "user_profile": {"personal_color": "Winter"},
            "swipe_history": {},
            "wear_history": {},
            "interaction_logs": [],
        }, f)

    try:
        from Core.recommend import recommend

        results = recommend(
            inventory_path=inv_path,
            db_path=tmp_db,
            checkpoint_path=model_path,
            weather="hot",
            occasion="work",
            top_k=3,
            max_candidates=20,
        )

        check("E2E returns list", isinstance(results, list))
        if results:
            check("E2E returns outfits with scores",
                  all("raw_score" in r for r in results))
            check("E2E outfit has required fields",
                  all(k in results[0] for k in [
                      "slots", "base_score",
                      "l2_score", "l3_score", "raw_score",
                  ]))
            check("E2E scores are reasonable",
                  all(0 <= r["base_score"] <= 100 for r in results))
        else:
            print("  [WARN] No outfits returned — may need more data or different categories.")
    finally:
        os.remove(tmp_db)


# =========================================================================
# Data Pipeline Outputs
# =========================================================================
def test_data_pipeline():
    print("\n=== Data Pipeline Outputs ===")

    inv_path = "data/polyvore_disjoint/inventory.json"
    emb_path = "data/polyvore_disjoint/embeddings.npy"

    check("Inventory file exists", os.path.exists(inv_path))
    check("Embeddings file exists", os.path.exists(emb_path))

    if os.path.exists(inv_path):
        with open(inv_path) as f:
            inv = json.load(f)
        check("Inventory is non-empty", len(inv) > 0, f"count={len(inv)}")
        if inv:
            item = inv[0]
            check("Item has item_id", "item_id" in item)
            check("Item has category", "category" in item)
            check("Item has dominant_colors", "dominant_colors" in item)
            check("Item has attributes", "attributes" in item)
            check("Dominant colors has 3 values",
                  len(item.get("dominant_colors", [])) == 3)
            attrs = item.get("attributes", {})
            check("Attributes has formality", "formality" in attrs)
            check("Attributes has warmth", "warmth" in attrs)

    if os.path.exists(emb_path):
        embs = np.load(emb_path)
        check("Embeddings shape is (N, 512)", embs.shape[1] == 512,
              f"shape={embs.shape}")

    # Images
    img_dir = "data/polyvore_disjoint/images"
    nobg_dir = "data/polyvore_disjoint/images_nobg"
    if os.path.exists(img_dir):
        n_imgs = len([f for f in os.listdir(img_dir) if f.endswith(('.jpg', '.png'))])
        check("Images directory has files", n_imgs > 0, f"count={n_imgs}")
    if os.path.exists(nobg_dir):
        n_nobg = len([f for f in os.listdir(nobg_dir) if f.endswith(('.jpg', '.png'))])
        check("No-bg images exist", n_nobg > 0, f"count={n_nobg}")


# =========================================================================
# Main
# =========================================================================
if __name__ == "__main__":
    os.chdir(os.path.dirname(os.path.abspath(__file__)))

    print("=" * 60)
    print("  Svibe Integration Test Suite")
    print("=" * 60)

    test_data_pipeline()
    test_layer2()
    test_layer3()
    test_layer4()
    test_layer5()
    test_layer1()
    test_e2e()

    print(f"\n{'=' * 60}")
    print(f"  Results: {PASS} passed, {FAIL} failed")
    print(f"{'=' * 60}")

    sys.exit(1 if FAIL > 0 else 0)
