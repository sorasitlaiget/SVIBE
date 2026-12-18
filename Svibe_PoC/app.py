"""
Svibe PoC — Streamlit Demo
============================
Simple demo UI for the 5-layer recommendation pipeline.

    streamlit run app.py
"""

import streamlit as st
import json, os, sys, importlib
from pathlib import Path

sys.dont_write_bytecode = True

from Core.layer1_vision import load_model

st.set_page_config(page_title="Svibe", layout="wide")

# ---------- Paths ----------
BASE = Path(__file__).parent
INV_USER = BASE / "data" / "user_wardrobe" / "inventory.json"
INV_POLY = BASE / "data" / "polyvore_disjoint" / "inventory.json"
INVENTORY_PATH = str(INV_USER if INV_USER.exists() else INV_POLY)

CKPT_USER = BASE / "data" / "user_wardrobe" / "compatibility_model.pth"
CKPT_FULL = BASE / "data" / "polyvore_disjoint_full" / "compatibility_model.pth"
CKPT_POLY = BASE / "data" / "polyvore_disjoint" / "compatibility_model.pth"
for p in [CKPT_USER, CKPT_FULL, CKPT_POLY]:
    if p.exists():
        CHECKPOINT_PATH = str(p)
        break
else:
    CHECKPOINT_PATH = str(CKPT_POLY)

DB_PATH = str(BASE / "data" / "user_database.json")


@st.cache_resource
def get_model():
    return load_model(CHECKPOINT_PATH)


# ---------- Sidebar ----------
st.sidebar.title("Svibe")
st.sidebar.caption("Proactive Fashion Recommendation")

occasion = st.sidebar.selectbox("Occasion", ["casual", "work", "date_night", "formal_event", "sport"])
weather = st.sidebar.selectbox("Weather", ["auto", "hot", "warm", "mild", "cold"])
top_k = st.sidebar.slider("Outfits to show", 1, 10, 3)
max_cand = st.sidebar.slider("Candidates to sample", 20, 200, 50, step=10)

# ---------- User Profile ----------
if os.path.exists(DB_PATH):
    with open(DB_PATH) as f:
        db = json.load(f)
    profile = db.get("user_profile", {})
    pc = db.get("personal_color_detail", {})
    st.sidebar.markdown("---")
    sub = pc.get('sub_season', profile.get('personal_color', '—'))
    base = profile.get('personal_color', '—')
    st.sidebar.markdown(f"**Personal Color:** {sub}")
    if base != sub:
        st.sidebar.markdown(f"**Color Group:** {base}")

# ---------- Main ----------
st.title("Today's Looks")

if st.button("Get Recommendations ✨", type="primary"):
    with st.spinner("Running 5-layer pipeline…"):
        for _mn in list(sys.modules):
            if _mn.startswith("Core") and _mn != "Core.layer1_vision":
                del sys.modules[_mn]
        from Core.recommend import recommend
        results = recommend(
            inventory_path=INVENTORY_PATH,
            db_path=DB_PATH,
            checkpoint_path=CHECKPOINT_PATH,
            weather=weather,
            occasion=occasion,
            top_k=top_k,
            max_candidates=max_cand,
            model=get_model(),
        )
    st.session_state["results"] = results

results = st.session_state.get("results", [])

if not results:
    st.info("Press the button above to generate outfit recommendations.")
else:
    for i, outfit in enumerate(results):
        slots = outfit.get("slots", {})
        images = outfit.get("images", {})

        with st.container():
            st.markdown(f"### Outfit #{i+1}  ({outfit['num_pieces']} pieces)")

            img_paths = []
            for slot, path in images.items():
                if path and os.path.exists(path):
                    img_paths.append((slot, path))

            if img_paths:
                n = len(img_paths)
                cols = st.columns(n, gap="small")
                for j, (slot, path) in enumerate(img_paths):
                    with cols[j]:
                        st.image(path, caption=f"{slot}", use_container_width=True)

            c1, c2, c3, c4 = st.columns(4)
            c1.metric("Base (L1)", f"{outfit['base_score']:.1f}")
            c2.metric("+ Pref (L2)", f"{outfit['l2_score']:.1f}")
            c3.metric("+ Context (L3)", f"{outfit['l3_score']:.1f}")
            c4.metric("Final", f"{outfit['raw_score']:.1f}")

            l2_notes = outfit.get("l2_notes", [])
            l3_notes = outfit.get("l3_notes", [])
            if isinstance(l3_notes, str):
                l3_notes = [l3_notes]
            if isinstance(l2_notes, str):
                l2_notes = [l2_notes]
            all_notes = [n for n in l2_notes + l3_notes if n]
            if all_notes:
                st.caption(" | ".join(all_notes[:4]))

            bc1, bc2, bc3, _ = st.columns(4)
            if bc1.button("👍 Like", key=f"like_{i}"):
                from Core.layer5_feedback import record_feedback
                record_feedback(slots, action="like", db_path=DB_PATH)
                st.toast(f"Liked outfit #{i+1}")
            if bc2.button("⏭️ Skip", key=f"skip_{i}"):
                from Core.layer5_feedback import record_feedback
                record_feedback(slots, action="skip", db_path=DB_PATH)
                st.toast(f"Skipped outfit #{i+1}")
            if bc3.button("✅ Wear", key=f"wear_{i}"):
                from Core.layer5_feedback import record_feedback
                record_feedback(slots, action="wear_confirm", db_path=DB_PATH)
                st.toast(f"Marked as worn!")

            st.divider()

# ---------- Closet ----------
with st.expander("My Closet"):
    if os.path.exists(INVENTORY_PATH):
        with open(INVENTORY_PATH) as f:
            items = json.load(f)
        st.write(f"**{len(items)} items**")
        cats = sorted(set(it.get("category", "") for it in items))
        sel_cat = st.selectbox("Filter", ["All"] + cats)
        filtered = items if sel_cat == "All" else [it for it in items if it.get("category") == sel_cat]
        cols = st.columns(6)
        for j, it in enumerate(filtered):
            with cols[j % 6]:
                img = it.get("image_path", "")
                if img and os.path.exists(img):
                    st.image(img, caption=it["item_id"][:10], width=90)
