"""
Svibe — End-to-End Recommendation Engine
==========================================
Chains all 5 layers into a multi-slot outfit recommendation pipeline:

    L1 (Vision)     → pairwise compatibility across all slots
    L2 (Preference) → personal colour + swipe history
    L3 (Context)    → weather + occasion + calendar
    L4 (Ranking)    → deadstock revival + recency penalty + diversity
    L5 (Feedback)   → closed-loop recording

Outfit slots::

    Required : top, bottom
    Optional : outerwear, shoes, bag, accessory

Usage::

    python -m Core.recommend --weather hot --occasion work --top-k 3
"""

import json
import os
import random
import logging
import argparse
from typing import Dict, List, Any, Optional

from Core.layer1_vision import load_model, compute_compatibility
from Core.layer2_preference import process_layer2
from Core.layer3_context import process_layer3, fetch_weather
from Core.layer4_ranking import (
    calculate_raw_composite_score,
    apply_wardrobe_heuristics,
    apply_diversity_filter,
)
from Core.layer5_feedback import (
    get_wear_history,
    record_feedback,
    initialize_user_database,
)

logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

SLOT_CATEGORIES: Dict[str, List[str]] = {
    "top": ["tops"],
    "bottom": ["bottoms"],
    "outerwear": ["outerwear"],
    "all-body": ["all-body"],
    "shoes": ["shoes"],
    "bag": ["bags"],
    "hat": ["hats"],
    "jewellery": ["jewellery"],
    "sunglasses": ["sunglasses"],
    "scarf": ["scarves"],
    "belt": ["belts"],
    "watch": ["watches"],
    "tie": ["ties"],
    "accessory": ["accessories"],
}


def load_inventory(
    path: str = "data/polyvore_disjoint/inventory.json",
) -> List[Dict[str, Any]]:
    with open(path, "r") as f:
        return json.load(f)


def load_user_db(path: str = "data/user_database.json") -> Dict[str, Any]:
    if not os.path.exists(path):
        initialize_user_database(path)
    with open(path, "r") as f:
        return json.load(f)


def group_by_slot(inventory: List[Dict[str, Any]]) -> Dict[str, List[Dict[str, Any]]]:
    """Group inventory items into outfit slots based on category."""
    cat_to_slot = {}
    for slot, cats in SLOT_CATEGORIES.items():
        for cat in cats:
            cat_to_slot[cat] = slot

    groups: Dict[str, List[Dict[str, Any]]] = {}
    for item in inventory:
        cat = item.get("category", "").lower()
        slot = cat_to_slot.get(cat)
        if slot:
            groups.setdefault(slot, []).append(item)
    return groups


def _avg_pairwise_compatibility(model, items: List[Dict[str, Any]]) -> float:
    """Average pairwise L1 compatibility score across all item pairs.
    Uses cached embeddings from inventory when available, falls back to model inference."""
    import numpy as np
    import torch
    import torch.nn.functional as F

    embeddings = []
    for item in items:
        emb = item.get("embedding")
        if emb is not None:
            embeddings.append(torch.tensor(emb, dtype=torch.float32))
        else:
            path = item.get("image_path", "")
            if os.path.exists(path):
                embeddings.append(_compute_single_embedding(model, path))
            else:
                return 50.0

    if len(embeddings) < 2:
        return 50.0

    scores = []
    for i in range(len(embeddings)):
        for j in range(i + 1, len(embeddings)):
            sim = F.cosine_similarity(
                embeddings[i].unsqueeze(0), embeddings[j].unsqueeze(0)
            ).item()
            scores.append(max(0.0, (sim + 1) / 2) * 100)
    return sum(scores) / len(scores)


def _compute_single_embedding(model, image_path: str):
    """Compute embedding for a single image (fallback when no cached embedding)."""
    import torch
    from PIL import Image as PILImage
    transform = model.get_preprocess()
    device = next(model.parameters()).device
    img = transform(PILImage.open(image_path).convert("RGB")).unsqueeze(0).to(device)
    model.eval()
    with torch.no_grad():
        return model(img).cpu().squeeze(0)


def _filter_slot_pools(
    slots: Dict[str, List[Dict[str, Any]]],
    weather: str,
    occasion: str,
) -> Dict[str, List[Dict[str, Any]]]:
    """Pre-filter slot pools: hard-block items absolutely incompatible with context."""
    occ = "date" if occasion == "date_night" else occasion
    filtered = {}

    for slot_name, items in slots.items():
        kept = []
        for item in items:
            attrs = item.get("attributes", {})
            sub_type = attrs.get("sub_type", "")
            w_val = attrs.get("warmth", {})
            warmth = w_val.get("label", "medium") if isinstance(w_val, dict) else str(w_val)
            f_val = attrs.get("formality", {})
            formality = f_val.get("label", "casual") if isinstance(f_val, dict) else str(f_val)

            # === Weather hard blocks ===
            if sub_type == "beanie" and weather != "cold":
                continue
            if sub_type in ("hoodie", "sweatshirt") and weather == "hot":
                continue
            if sub_type == "sweater" and weather == "hot":
                continue
            if slot_name == "scarf" and weather != "cold":
                continue
            if warmth == "heavy" and weather == "hot":
                continue
            if sub_type == "sandals" and weather == "cold":
                continue
            if sub_type == "boots" and weather == "hot":
                continue

            # === Occasion hard blocks ===
            if sub_type == "sandals" and occ in ("work", "formal_event", "business"):
                continue
            if sub_type == "shorts" and occ in ("work", "formal_event", "business"):
                continue
            if sub_type == "sneakers" and occ in ("formal_event",):
                continue
            if formality == "sport" and occ in ("work", "formal_event") and slot_name in ("top", "bottom", "all-body", "shoes"):
                continue

            kept.append(item)

        filtered[slot_name] = kept if kept else items
    return filtered


def _build_candidate_outfits(
    slots: Dict[str, List[Dict[str, Any]]],
    max_candidates: int = 100,
) -> List[Dict[str, Dict[str, Any]]]:
    """
    Generate candidate outfits by combining items from each slot.

    Required: (top + bottom) OR all-body
    Optional: outerwear, shoes, bag, accessory (picked randomly if available)
    """
    candidates = []

    tops = slots.get("top", [])
    bottoms = slots.get("bottom", [])
    all_body = slots.get("all-body", [])

    OPTIONAL_SLOTS = [
        ("outerwear",  0.4),
        ("shoes",      0.5),
        ("bag",        0.3),
        ("hat",        0.3),
        ("jewellery",  0.3),
        ("sunglasses", 0.2),
        ("scarf",      0.2),
        ("belt",       0.3),
        ("watch",      0.2),
        ("tie",        0.15),
        ("accessory",  0.2),
    ]

    for _ in range(max_candidates):
        outfit: Dict[str, Dict[str, Any]] = {}

        if all_body and random.random() < 0.3:
            outfit["all-body"] = random.choice(all_body)
        elif tops and bottoms:
            outfit["top"] = random.choice(tops)
            outfit["bottom"] = random.choice(bottoms)
        elif tops:
            outfit["top"] = random.choice(tops)
        elif bottoms:
            outfit["bottom"] = random.choice(bottoms)
        else:
            continue

        for slot_name, prob in OPTIONAL_SLOTS:
            items = slots.get(slot_name, [])
            if items and random.random() < prob:
                outfit[slot_name] = random.choice(items)

        # Hard block: heavy top/all-body + outerwear = never
        if "outerwear" in outfit:
            main = outfit.get("top", outfit.get("all-body", {}))
            if main:
                main_attrs = main.get("attributes", {})
                w = main_attrs.get("warmth", {})
                wl = w.get("label", "") if isinstance(w, dict) else str(w)
                main_sub = main_attrs.get("sub_type", "")
                if wl == "heavy" or main_sub in ("hoodie", "sweatshirt"):
                    del outfit["outerwear"]

        # Hard block: extreme formality clash (formal top + sport bottom, etc.)
        top_item = outfit.get("top", outfit.get("all-body"))
        bot_item = outfit.get("bottom")
        if top_item and bot_item:
            ta = top_item.get("attributes", {})
            ba = bot_item.get("attributes", {})
            tf = ta.get("formality", {})
            bf = ba.get("formality", {})
            top_f = tf.get("label", "") if isinstance(tf, dict) else str(tf)
            bot_f = bf.get("label", "") if isinstance(bf, dict) else str(bf)
            top_sub = ta.get("sub_type", "")
            bot_sub = ba.get("sub_type", "")
            extreme_clash = (
                (top_f in ("formal", "business") and bot_f == "sport")
                or (top_f == "sport" and bot_f in ("formal", "business"))
                or (top_sub == "dress shirt" and bot_sub in ("shorts",))
            )
            if extreme_clash:
                continue

        candidates.append(outfit)

    return candidates


def recommend(
    inventory_path: str = "data/polyvore_disjoint/inventory.json",
    db_path: str = "data/user_database.json",
    checkpoint_path: str = "data/polyvore_disjoint/compatibility_model.pth",
    weather: str = "hot",
    occasion: str = "work",
    calendar_events: Optional[List[Dict[str, str]]] = None,
    top_k: int = 3,
    max_candidates: int = 100,
    lat: float = 13.7563,
    lon: float = 100.5018,
    model=None,
) -> List[Dict[str, Any]]:
    """
    Full 5-layer recommendation pipeline with multi-slot outfits.

    1. Load model, inventory, user DB
    2. Group items by slot
    3. Generate candidate outfits via random sampling
    4. Score each outfit through L1→L2→L3→L4
    5. Return top-K diverse outfits

    Pass weather="auto" to fetch real weather from Open-Meteo API.
    Pass a pre-loaded model to skip loading.
    """
    if model is None:
        logger.info("Loading model …")
        model = load_model(checkpoint_path)

    logger.info("Loading inventory: %s", inventory_path)
    inventory = load_inventory(inventory_path)

    if weather == "auto":
        weather_data = fetch_weather(lat=lat, lon=lon)
        weather = weather_data["category"]
        logger.info("Auto weather: %s (%.1f°C, %s)",
                     weather, weather_data["temp_c"], weather_data["description"])

    logger.info("Loading user database: %s", db_path)
    db = load_user_db(db_path)
    user_profile = db.get("user_profile", {"personal_color": "Winter"})
    swipe_history = db.get("swipe_history", {})
    wear_history = db.get("wear_history", {})

    slots = group_by_slot(inventory)
    for slot_name, items in sorted(slots.items()):
        logger.info("  Slot %-12s: %d items", slot_name, len(items))

    slots = _filter_slot_pools(slots, weather, occasion)
    for slot_name, items in sorted(slots.items()):
        logger.info("  Filtered %-8s: %d items", slot_name, len(items))

    outfit_candidates = _build_candidate_outfits(slots, max_candidates)
    logger.info("Generated %d candidate outfits", len(outfit_candidates))

    scored = []
    for outfit in outfit_candidates:
        items_list = list(outfit.values())
        if len(items_list) < 2:
            continue

        base_score = _avg_pairwise_compatibility(model, items_list)

        l2 = process_layer2(base_score, outfit, user_profile, swipe_history)

        l3 = process_layer3(
            l2["layer2_score"], outfit,
            weather=weather, occasion=occasion,
            calendar_events=calendar_events,
        )

        raw = calculate_raw_composite_score(
            base_score=base_score,
            pc_adjustment=l2["pc_adjustment"],
            swipe_adjustment=l2["swipe_adjustment"],
            weather_delta=l3["weather_delta"],
            occasion_delta=l3["occasion_delta"],
            calendar_delta=l3["calendar_delta"],
            coherence_delta=l3.get("coherence_delta", 0.0),
        )

        slot_ids = {slot: item["item_id"] for slot, item in outfit.items()}
        slot_images = {slot: item.get("image_path", "") for slot, item in outfit.items()}
        slot_categories = {slot: item.get("category", "") for slot, item in outfit.items()}

        scored.append({
            "slots": slot_ids,
            "images": slot_images,
            "categories": slot_categories,
            "num_pieces": len(outfit),
            "top_id": slot_ids.get("top", slot_ids.get("all-body", "")),
            "bottom_id": slot_ids.get("bottom", ""),
            "top_category": slot_categories.get("top", slot_categories.get("all-body", "")),
            "bottom_category": slot_categories.get("bottom", ""),
            "top_image": slot_images.get("top", slot_images.get("all-body", "")),
            "bottom_image": slot_images.get("bottom", ""),
            "base_score": base_score,
            "l2_score": l2["layer2_score"],
            "l3_score": l3["layer3_score"],
            "raw_score": raw,
            "l2_notes": l2["notes"],
            "l3_notes": l3["context_notes"],
        })

    if not scored:
        logger.warning("No valid candidate outfits.")
        return []

    ranked = apply_wardrobe_heuristics(scored, wear_history)
    results = apply_diversity_filter(ranked, top_k=top_k)

    logger.info("Returning top-%d outfits from %d candidates", len(results), len(scored))
    return results


def print_recommendations(results: List[Dict[str, Any]]) -> None:
    if not results:
        print("No recommendations available.")
        return

    print(f"\n{'='*70}")
    print(f"  Svibe Recommendations ({len(results)} outfits)")
    print(f"{'='*70}")
    for i, r in enumerate(results, 1):
        slots = r.get("slots", {})
        slot_str = " + ".join(f"{s}:{iid[:8]}" for s, iid in slots.items())
        print(f"\n  #{i}  [{r['num_pieces']} pieces] {slot_str}")
        print(f"      Base: {r['base_score']:.1f}  →  L2: {r['l2_score']:.1f}  →  L3: {r['l3_score']:.1f}")
        print(f"      Final raw: {r['raw_score']:.1f}  "
              f"(DS: {r.get('deadstock_boost', 0):+.1f}, RP: {r.get('recency_penalty', 0):+.1f})")
        print(f"      {r['l2_notes']}")
        print(f"      {r['l3_notes']}")
    print(f"\n{'='*70}\n")


def swipe_and_recommend(
    outfit_index: int,
    action: str,
    results: List[Dict[str, Any]],
    db_path: str = "data/user_database.json",
    **recommend_kwargs,
) -> List[Dict[str, Any]]:
    """
    Record swipe feedback for a recommended outfit, then re-run recommendations.

    Parameters
    ----------
    outfit_index : 0-based index into the results list
    action       : "like" or "skip"
    results      : previous recommendation results
    recommend_kwargs : forwarded to recommend()

    Returns
    -------
    New recommendation results reflecting updated preferences.
    """
    if outfit_index < 0 or outfit_index >= len(results):
        logger.warning("Invalid outfit index %d", outfit_index)
        return results

    outfit = results[outfit_index]
    slot_ids = outfit.get("slots", {})

    feedback = record_feedback(slot_ids, action=action, db_path=db_path)
    logger.info("Recorded '%s' for outfit #%d: %s", action, outfit_index + 1,
                " + ".join(f"{s}:{i}" for s, i in slot_ids.items()))

    recommend_kwargs["db_path"] = db_path
    return recommend(**recommend_kwargs)


def interactive_session(
    inventory_path: str,
    db_path: str,
    checkpoint_path: str,
    weather: str,
    occasion: str,
    calendar_events: Optional[List[Dict[str, str]]] = None,
    top_k: int = 5,
    max_candidates: int = 200,
) -> None:
    """Interactive swipe session: view outfits, like/skip, see recommendations change."""
    common = dict(
        inventory_path=inventory_path,
        db_path=db_path,
        checkpoint_path=checkpoint_path,
        weather=weather,
        occasion=occasion,
        calendar_events=calendar_events,
        top_k=top_k,
        max_candidates=max_candidates,
    )

    results = recommend(**common)
    print_recommendations(results)

    print("  Interactive mode — type a command:")
    print("    like <n>   — like outfit #n")
    print("    skip <n>   — skip outfit #n")
    print("    wear <n>   — confirm you wore outfit #n")
    print("    occasion <type>  — change occasion (work/casual/date/formal_event)")
    print("    refresh    — re-run recommendations")
    print("    quit       — exit\n")

    while True:
        try:
            cmd = input("  svibe> ").strip().lower()
        except (EOFError, KeyboardInterrupt):
            print("\n  Bye!")
            break

        if not cmd:
            continue

        parts = cmd.split()
        verb = parts[0]

        if verb == "quit":
            print("  Bye!")
            break
        elif verb in ("like", "skip", "wear"):
            if len(parts) < 2 or not parts[1].isdigit():
                print("  Usage: like <outfit_number>")
                continue
            idx = int(parts[1]) - 1
            action = "wear_confirm" if verb == "wear" else verb
            results = swipe_and_recommend(idx, action, results, **common)
            print_recommendations(results)
        elif verb == "occasion":
            if len(parts) < 2:
                print("  Usage: occasion <work|casual|date|formal_event>")
                continue
            common["occasion"] = parts[1]
            results = recommend(**common)
            print_recommendations(results)
        elif verb == "refresh":
            results = recommend(**common)
            print_recommendations(results)
        else:
            print(f"  Unknown command: {verb}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Svibe Recommendation Engine")
    parser.add_argument("--inventory", default="data/polyvore_disjoint/inventory.json")
    parser.add_argument("--db", default="data/user_database.json")
    parser.add_argument("--checkpoint", default="data/polyvore_disjoint/compatibility_model.pth")
    parser.add_argument("--weather", default="hot",
                        choices=["hot", "warm", "mild", "cold", "auto"])
    parser.add_argument("--occasion", default="casual",
                        choices=["work", "casual", "date", "formal_event"])
    parser.add_argument("--calendar", type=str, default=None,
                        help="Calendar events as JSON, e.g. '[{\"name\":\"Meeting\",\"formality\":\"business\"}]'")
    parser.add_argument("--top-k", type=int, default=5)
    parser.add_argument("--max-candidates", type=int, default=200)
    parser.add_argument("--interactive", action="store_true",
                        help="Interactive swipe session")
    args = parser.parse_args()

    calendar_events = None
    if args.calendar:
        calendar_events = json.loads(args.calendar)

    if args.interactive:
        interactive_session(
            inventory_path=args.inventory,
            db_path=args.db,
            checkpoint_path=args.checkpoint,
            weather=args.weather,
            occasion=args.occasion,
            calendar_events=calendar_events,
            top_k=args.top_k,
            max_candidates=args.max_candidates,
        )
    else:
        results = recommend(
            inventory_path=args.inventory,
            db_path=args.db,
            checkpoint_path=args.checkpoint,
            weather=args.weather,
            occasion=args.occasion,
            calendar_events=calendar_events,
            top_k=args.top_k,
            max_candidates=args.max_candidates,
        )
        print_recommendations(results)
