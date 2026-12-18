"""
Svibe Layer 3 — Contextual Filtering
======================================
Multi-slot contextual filtering using pipeline-extracted attributes.

Signals:
  - **Weather**  — real Open-Meteo API (free, no key) or manual override
  - **Occasion** — formality vs. social dress-code
  - **Calendar** — highest-formality event of the day
  - **Sleeve**   — sleeve-length penalties for formal contexts
"""

import os
import logging
from typing import Dict, Any, List, Optional

import requests

logger = logging.getLogger(__name__)

WARMTH_WEATHER: Dict[tuple, float] = {
    ("light", "hot"):  +5.0,
    ("light", "warm"): +2.0,
    ("light", "mild"):  0.0,
    ("light", "cold"): -15.0,
    ("medium", "hot"):   0.0,
    ("medium", "warm"): +3.0,
    ("medium", "mild"): +3.0,
    ("medium", "cold"): -5.0,
    ("heavy", "hot"):  -20.0,
    ("heavy", "warm"): -8.0,
    ("heavy", "mild"): +3.0,
    ("heavy", "cold"): +15.0,
}

FORMALITY_OCCASION: Dict[tuple, float] = {
    ("casual",       "work"):  -15.0,
    ("casual",       "casual"): +6.0,
    ("casual",       "date"):   +2.0,
    ("casual",       "formal_event"): -30.0,
    ("smart_casual", "work"):  +8.0,
    ("smart_casual", "casual"): +4.0,
    ("smart_casual", "date"):   +8.0,
    ("smart_casual", "formal_event"): -5.0,
    ("business",     "work"): +15.0,
    ("business",     "casual"): -5.0,
    ("business",     "date"):   +2.0,
    ("business",     "formal_event"): +8.0,
    ("formal",       "work"): +10.0,
    ("formal",       "casual"): -8.0,
    ("formal",       "date"):   +5.0,
    ("formal",       "formal_event"): +15.0,
    ("sport",        "work"): -30.0,
    ("sport",        "casual"): +3.0,
    ("sport",        "date"): -10.0,
    ("sport",        "formal_event"): -35.0,
    ("sport",        "sport"): +15.0,
    ("casual",       "sport"): +5.0,
    ("smart_casual", "sport"): -5.0,
    ("business",     "sport"): -15.0,
    ("formal",       "sport"): -20.0,
}

SLEEVE_PENALTIES: Dict[tuple, float] = {
    ("sleeveless", "work"):         -25.0,
    ("sleeveless", "formal_event"): -25.0,
    ("sleeveless", "business"):     -20.0,
}

CLOTHING_SLOTS = {"top", "bottom", "all-body", "outerwear"}

SLEEVE_WEATHER_PENALTIES: Dict[tuple, float] = {
    ("long_sleeve", "hot"):  -18.0,
    ("long_sleeve", "warm"): -5.0,
    ("sleeveless",  "cold"): -25.0,
    ("short_sleeve","cold"): -8.0,
}

CATEGORY_WEATHER_BLOCK: Dict[tuple, float] = {
    ("scarf", "hot"):  -40.0,
    ("scarf", "warm"): -35.0,
    ("scarf", "mild"): -8.0,
}

SUBTYPE_WEATHER_BLOCK: Dict[tuple, float] = {
    # Beanie: ONLY in cold — absolute ban otherwise
    ("beanie", "hot"):  -100.0,
    ("beanie", "warm"): -100.0,
    ("beanie", "mild"): -50.0,
    ("beanie", "cold"): +5.0,
    # Hoodie/sweatshirt: not in hot
    ("hoodie",     "hot"):  -50.0,
    ("hoodie",     "warm"): -10.0,
    ("hoodie",     "cold"): +8.0,
    ("sweatshirt", "hot"):  -50.0,
    ("sweatshirt", "warm"): -10.0,
    ("sweatshirt", "cold"): +8.0,
    # Sweater: not in hot
    ("sweater", "hot"):  -40.0,
    ("sweater", "warm"): -5.0,
    ("sweater", "cold"): +10.0,
    # Boots: bad in hot, good in cold
    ("boots",  "hot"):  -25.0,
    ("boots",  "cold"): +8.0,
    # Sandals: bad in cold
    ("sandals", "cold"): -25.0,
    ("sandals", "mild"): -5.0,
    # Shorts: bad in cold
    ("shorts",  "cold"): -25.0,
    # Sun hat: bad in cold, good in hot
    ("sun hat", "cold"): -20.0,
    ("sun hat", "hot"):  +5.0,
    # Crop top: good in hot, bad in cold
    ("crop top", "hot"):  +3.0,
    ("crop top", "cold"): -15.0,
}

CATEGORY_WEATHER_COLD_PENALTY: Dict[tuple, float] = {
    ("sunglasses", "cold"): -10.0,
}

SUBTYPE_OCCASION_BLOCK: Dict[tuple, float] = {
    # Shorts: blocked in all formal contexts
    ("shorts",   "work"):         -30.0,
    ("shorts",   "formal_event"): -40.0,
    ("shorts",   "business"):     -35.0,
    # Skirt: not for sport
    ("skirt",    "sport"):        -20.0,
    # Jeans: too casual for formal
    ("jeans",    "work"):         -10.0,
    ("jeans",    "formal_event"): -25.0,
    ("jeans",    "business"):     -15.0,
    # Sneakers: blocked in formal contexts
    ("sneakers", "work"):         -15.0,
    ("sneakers", "formal_event"): -30.0,
    ("sneakers", "business"):     -20.0,
    # Sandals: blocked in formal, penalized on date
    ("sandals",  "work"):         -30.0,
    ("sandals",  "formal_event"): -40.0,
    ("sandals",  "business"):     -35.0,
    ("sandals",  "date"):         -15.0,
    # Flats: penalized in formal contexts
    ("flats",    "formal_event"): -15.0,
    ("flats",    "business"):     -8.0,
    ("flats",    "work"):         -5.0,
    # Hoodie/sweatshirt: not for work/formal
    ("hoodie",     "work"):         -25.0,
    ("hoodie",     "formal_event"): -40.0,
    ("hoodie",     "business"):     -30.0,
    ("sweatshirt", "work"):         -25.0,
    ("sweatshirt", "formal_event"): -40.0,
    ("sweatshirt", "business"):     -30.0,
    # Tank top: not for work/formal
    ("tank top",   "work"):         -20.0,
    ("tank top",   "formal_event"): -35.0,
    ("tank top",   "business"):     -25.0,
    # Crop top: not for work/formal
    ("crop top",   "work"):         -15.0,
    ("crop top",   "formal_event"): -30.0,
    ("crop top",   "business"):     -20.0,
}

SLOT_FORMALITY_OVERRIDES: Dict[tuple, float] = {
    ("shoes",  "casual", "work"):         -12.0,
    ("shoes",  "casual", "formal_event"): -20.0,
    ("shoes",  "sport",  "work"):         -18.0,
    ("shoes",  "sport",  "formal_event"): -25.0,
    ("bottom", "casual", "work"):         -10.0,
    ("bottom", "casual", "formal_event"): -18.0,
    ("bottom", "sport",  "work"):         -15.0,
    ("bottom", "sport",  "formal_event"): -22.0,
    ("bag",    "sport",  "work"):         -10.0,
    ("bag",    "sport",  "formal_event"): -15.0,
    ("all-body", "casual", "work"):         -12.0,
    ("all-body", "casual", "formal_event"): -20.0,
    ("all-body", "sport",  "work"):         -25.0,
    ("all-body", "sport",  "formal_event"): -35.0,
    ("top",      "sport",  "work"):         -20.0,
    ("top",      "sport",  "formal_event"): -35.0,
    ("outerwear", "sport", "work"):         -15.0,
    ("outerwear", "sport", "formal_event"): -25.0,
    ("outerwear", "casual","formal_event"): -12.0,
}

SLOT_WEIGHTS = {
    "top": 1.0,
    "bottom": 1.0,
    "all-body": 1.5,
    "outerwear": 0.8,
    "shoes": 0.5,
    "hat": 0.4,
    "scarf": 0.4,
    "tie": 0.4,
    "jewellery": 0.3,
    "sunglasses": 0.3,
    "belt": 0.3,
    "watch": 0.2,
    "bag": 0.3,
    "accessory": 0.2,
}


# ---------------------------------------------------------------------------
# Real Weather API
# ---------------------------------------------------------------------------
def _temp_to_category(temp_c: float) -> str:
    if temp_c >= 32:
        return "hot"
    if temp_c >= 24:
        return "warm"
    if temp_c >= 15:
        return "mild"
    return "cold"


def fetch_weather(
    lat: float = 13.7563,
    lon: float = 100.5018,
    api_key: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Fetch current weather from Open-Meteo (free, no API key required).
    Falls back to defaults on failure.

    Default coordinates: Bangkok, Thailand.
    """
    url = "https://api.open-meteo.com/v1/forecast"
    try:
        resp = requests.get(url, params={
            "latitude": lat,
            "longitude": lon,
            "current": "temperature_2m,weather_code",
        }, timeout=5)
        resp.raise_for_status()
        data = resp.json()
        current = data["current"]
        temp = current["temperature_2m"]

        wmo_code = current.get("weather_code", 0)
        wmo_descriptions = {
            0: "clear sky", 1: "mainly clear", 2: "partly cloudy",
            3: "overcast", 45: "foggy", 48: "rime fog",
            51: "light drizzle", 53: "drizzle", 55: "heavy drizzle",
            61: "light rain", 63: "rain", 65: "heavy rain",
            71: "light snow", 73: "snow", 75: "heavy snow",
            80: "rain showers", 81: "moderate showers", 82: "heavy showers",
            95: "thunderstorm", 96: "thunderstorm with hail",
        }
        desc = wmo_descriptions.get(wmo_code, f"WMO code {wmo_code}")

        return {
            "category": _temp_to_category(temp),
            "temp_c": temp,
            "description": desc,
            "source": "open-meteo",
        }
    except Exception as e:
        logger.warning("Weather API failed: %s — using fallback", e)
        return {"category": "hot", "temp_c": 33.0, "description": "fallback", "source": "fallback"}


# ---------------------------------------------------------------------------
# Attribute Accessor
# ---------------------------------------------------------------------------
CATEGORY_WARMTH_DEFAULTS: Dict[str, str] = {
    "outerwear": "heavy",
    "scarves": "medium",
}

CATEGORY_FORMALITY_DEFAULTS: Dict[str, str] = {
    "tops": "casual",
    "bottoms": "casual",
    "shoes": "casual",
    "bags": "casual",
    "hats": "casual",
    "belts": "smart_casual",
    "ties": "business",
    "outerwear": "smart_casual",
}

SLEEVE_FROM_CATEGORY: Dict[str, str] = {
    "outerwear": "long_sleeve",
}


CONFIDENCE_THRESHOLDS: Dict[str, float] = {
    "warmth": 0.35,
    "formality": 0.35,
    "sleeve_length": 0.30,
}


def _attr_label(meta: Dict[str, Any], attr_name: str) -> str:
    attrs = meta.get("attributes", {})
    val = attrs.get(attr_name, {})

    threshold = CONFIDENCE_THRESHOLDS.get(attr_name, 0.35)
    if isinstance(val, dict):
        label = val.get("label", "unknown")
        conf = val.get("confidence", 0.0)
        if conf >= threshold:
            return label
    elif isinstance(val, str) and val != "unknown":
        return val

    cat = meta.get("category", "").lower()
    if attr_name == "warmth":
        return CATEGORY_WARMTH_DEFAULTS.get(cat, "medium")
    if attr_name == "formality":
        return CATEGORY_FORMALITY_DEFAULTS.get(cat, "casual")
    if attr_name == "sleeve_length":
        return SLEEVE_FROM_CATEGORY.get(cat, "unknown")
    return "unknown"


# ---------------------------------------------------------------------------
# Sub-scores (multi-slot)
# ---------------------------------------------------------------------------
def _item_weather_delta(meta: Dict[str, Any], weather: str, slot: str = "") -> float:
    warmth = _attr_label(meta, "warmth")
    base = WARMTH_WEATHER.get((warmth, weather), 0.0)
    sleeve_pen = 0.0
    if slot in CLOTHING_SLOTS:
        sleeve = _attr_label(meta, "sleeve_length")
        sleeve_pen = SLEEVE_WEATHER_PENALTIES.get((sleeve, weather), 0.0)
    return base + sleeve_pen


SANDAL_PENALTIES: Dict[str, float] = {
    "work": -30.0,
    "formal_event": -40.0,
    "business": -35.0,
    "date": -15.0,
}

SHORTS_PENALTIES: Dict[str, float] = {
    "work": -30.0,
    "formal_event": -40.0,
    "business": -35.0,
    "date": -8.0,
}


def _item_occasion_delta(meta: Dict[str, Any], occasion: str, slot: str = "") -> float:
    formality = _attr_label(meta, "formality")
    occ = "date" if occasion == "date_night" else occasion
    sub_type = meta.get("attributes", {}).get("sub_type", "")

    sleeve_pen = 0.0
    if slot in CLOTHING_SLOTS:
        sleeve = _attr_label(meta, "sleeve_length")
        sleeve_pen = SLEEVE_PENALTIES.get((sleeve, occ), 0.0)

    sandal_pen = SANDAL_PENALTIES.get(occ, 0.0) if sub_type == "sandals" else 0.0
    shorts_pen = SHORTS_PENALTIES.get(occ, 0.0) if sub_type == "shorts" else 0.0
    slot_pen = SLOT_FORMALITY_OVERRIDES.get((slot, formality, occ), 0.0)
    subtype_pen = SUBTYPE_OCCASION_BLOCK.get((sub_type, occ), 0.0)
    return (
        FORMALITY_OCCASION.get((formality, occ), 0.0)
        + sleeve_pen
        + sandal_pen
        + shorts_pen
        + slot_pen
        + subtype_pen
    )


def _layering_penalty(outfit_items: Dict[str, Dict[str, Any]], weather: str) -> float:
    """Penalise outerwear in hot/warm weather, long-sleeve+outerwear, and heavy+outerwear."""
    if "outerwear" not in outfit_items:
        return 0.0
    penalty = 0.0
    if weather == "hot":
        penalty = -35.0
    elif weather == "warm":
        penalty = -20.0
    elif weather == "mild":
        penalty = -3.0
    elif weather == "cold":
        penalty = +10.0
    top = outfit_items.get("top", outfit_items.get("all-body"))
    if top:
        sleeve = _attr_label(top, "sleeve_length")
        warmth = _attr_label(top, "warmth")
        if sleeve == "long_sleeve" and weather != "cold":
            penalty -= 30.0
        elif sleeve == "long_sleeve" and weather == "cold":
            penalty -= 5.0
        if warmth == "heavy":
            penalty -= 100.0
    return penalty


def _outfit_coherence_penalty(outfit_items: Dict[str, Dict[str, Any]]) -> float:
    """Penalise incoherent outfit combinations."""
    penalty = 0.0

    # Tie without business/formal top → penalty
    if "tie" in outfit_items:
        top = outfit_items.get("top", outfit_items.get("all-body"))
        if top:
            top_form = _attr_label(top, "formality")
            if top_form not in ("business", "formal"):
                penalty -= 20.0

    # Formality clash between top and bottom
    top = outfit_items.get("top", outfit_items.get("all-body"))
    bottom = outfit_items.get("bottom")
    if top and bottom:
        top_form = _attr_label(top, "formality")
        bot_form = _attr_label(bottom, "formality")
        hard_clash = {
            ("formal", "sport"), ("sport", "formal"),
            ("business", "sport"), ("sport", "business"),
            ("formal", "casual"), ("casual", "formal"),
        }
        soft_clash = {
            ("business", "casual"), ("casual", "business"),
        }
        if (top_form, bot_form) in hard_clash:
            penalty -= 25.0
        elif (top_form, bot_form) in soft_clash:
            penalty -= 12.0

    # Formality clash between top/all-body and shoes
    main = outfit_items.get("top", outfit_items.get("all-body"))
    shoes = outfit_items.get("shoes")
    if main and shoes:
        main_form = _attr_label(main, "formality")
        shoe_form = _attr_label(shoes, "formality")
        if (main_form, shoe_form) in {("formal", "sport"), ("business", "sport"), ("formal", "casual")}:
            penalty -= 15.0

    return penalty


def evaluate_weather_fit(
    outfit_items: Dict[str, Dict[str, Any]],
    weather: str = "hot",
) -> float:
    total = 0.0
    for slot, meta in outfit_items.items():
        w = SLOT_WEIGHTS.get(slot, 0.5)
        total += _item_weather_delta(meta, weather, slot=slot) * w
        total += CATEGORY_WEATHER_BLOCK.get((slot, weather), 0.0)
        total += CATEGORY_WEATHER_COLD_PENALTY.get((slot, weather), 0.0)
        sub = meta.get("attributes", {}).get("sub_type", "")
        if sub:
            total += SUBTYPE_WEATHER_BLOCK.get((sub, weather), 0.0)
    total += _layering_penalty(outfit_items, weather)
    return round(total, 2)


def evaluate_occasion_fit(
    outfit_items: Dict[str, Dict[str, Any]],
    occasion: str = "work",
) -> float:
    total = 0.0
    formalities = []
    for slot, meta in outfit_items.items():
        w = SLOT_WEIGHTS.get(slot, 0.5)
        total += _item_occasion_delta(meta, occasion, slot=slot) * w
        f = _attr_label(meta, "formality")
        if f != "unknown":
            formalities.append(f)

    if len(formalities) >= 2 and len(set(formalities)) == 1:
        total += 3.0
    return round(total, 2)


def evaluate_calendar_context(
    outfit_items: Dict[str, Dict[str, Any]],
    calendar_events: Optional[List[Dict[str, str]]] = None,
) -> float:
    if not calendar_events:
        return 0.0
    rank = {"casual": 0, "smart_casual": 1, "business": 2, "formal": 3}
    max_f = max(calendar_events, key=lambda e: rank.get(e.get("formality", "casual"), 0))
    occasion = max_f.get("formality", "casual")
    return evaluate_occasion_fit(outfit_items, occasion=occasion)


# ---------------------------------------------------------------------------
# Layer 3 Pipeline (multi-slot)
# ---------------------------------------------------------------------------
def process_layer3(
    layer2_score: float,
    outfit_items: Dict[str, Dict[str, Any]],
    weather: str = "hot",
    occasion: str = "work",
    calendar_events: Optional[List[Dict[str, str]]] = None,
) -> Dict[str, Any]:
    w_delta = evaluate_weather_fit(outfit_items, weather)
    o_delta = evaluate_occasion_fit(outfit_items, occasion)
    c_delta = evaluate_calendar_context(outfit_items, calendar_events)
    coherence = _outfit_coherence_penalty(outfit_items)

    total = w_delta + o_delta + c_delta + coherence
    score = round(max(0.0, min(100.0, layer2_score + total)), 2)

    return {
        "weather_delta": w_delta,
        "occasion_delta": o_delta,
        "calendar_delta": c_delta,
        "coherence_delta": coherence,
        "layer3_score": score,
        "context_notes": (
            f"Weather({w_delta:+.1f}) | "
            f"Occasion({o_delta:+.1f}) | "
            f"Calendar({c_delta:+.1f}) | "
            f"Coherence({coherence:+.1f})"
        ),
    }


# Backward-compatible wrapper
def process_layer3_context(
    layer2_score: float,
    top_meta: Dict[str, Any],
    bottom_meta: Dict[str, Any],
    weather: str = "hot",
    occasion: str = "work",
    calendar_events: Optional[List[Dict[str, str]]] = None,
) -> Dict[str, Any]:
    items = {"top": top_meta, "bottom": bottom_meta}
    return process_layer3(layer2_score, items, weather, occasion, calendar_events)


if __name__ == "__main__":
    print("[INFO] Smoke test — Layer 3: Context (multi-slot + weather API)")

    weather_info = fetch_weather()
    print(f"  Weather: {weather_info}")

    outfit = {
        "top": {
            "attributes": {
                "formality": {"label": "business", "confidence": 0.8},
                "warmth": {"label": "light", "confidence": 0.9},
                "sleeve_length": {"label": "long_sleeve", "confidence": 0.7},
            }
        },
        "bottom": {
            "attributes": {
                "formality": {"label": "business", "confidence": 0.75},
                "warmth": {"label": "medium", "confidence": 0.6},
            }
        },
        "shoes": {
            "attributes": {
                "formality": {"label": "business", "confidence": 0.7},
                "warmth": {"label": "medium", "confidence": 0.5},
            }
        },
    }

    res = process_layer3(50.0, outfit, weather="hot", occasion="work")
    print(f"  Business outfit at work (hot) → {res['layer3_score']}  {res['context_notes']}")

    casual_outfit = {
        "top": {"attributes": {"formality": {"label": "casual"}, "warmth": {"label": "light"}}},
        "bottom": {"attributes": {"formality": {"label": "casual"}, "warmth": {"label": "light"}}},
    }
    res2 = process_layer3(50.0, casual_outfit, weather="hot", occasion="work")
    print(f"  Casual outfit at work (hot)   → {res2['layer3_score']}  {res2['context_notes']}")

    assert res["layer3_score"] > res2["layer3_score"]
    print("[SUCCESS] Layer 3 smoke test passed.")
