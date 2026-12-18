# Svibe — Proactive Personal Fashion Recommendation

A context-aware outfit recommendation system that considers weather, occasion, personal color analysis, and wardrobe compatibility to suggest daily outfits.

## Architecture

**5-Layer Pipeline:**

1. **Vision (L1)** — OpenCLIP ViT-B/32 pairwise compatibility scoring
2. **Personalisation (L2)** — Personal color analysis + swipe history learning
3. **Context (L3)** — Weather filtering, occasion rules, outfit coherence (rule-based)
4. **Ranking (L4)** — Deadstock revival, recency penalty, diversity filter
5. **Feedback (L5)** — Like/skip/wear closed-loop recording

## Project Structure

```
Svibe/
├── Svibe_PoC/          # Python recommendation engine
│   ├── Core/           # 5-layer pipeline modules
│   ├── app.py          # Streamlit demo UI
│   └── data/           # Inventory, embeddings, wardrobe images
├── svibe_app/          # Flutter mobile app
│   └── lib/
│       ├── screens/    # Auth, Camera, Wardrobe, Swipe, etc.
│       ├── providers/  # Riverpod state management
│       └── services/   # API, Firestore, Weather
└── svibe_backend/      # FastAPI backend server
```

## Tech Stack

| Component | Technology |
|-----------|-----------|
| ML Backbone | OpenCLIP ViT-B/32 (laion2b_s34b_b79k) |
| Demo UI | Streamlit |
| Mobile App | Flutter 3.38 + Dart 3.10 |
| State Management | Riverpod |
| Backend | FastAPI |
| Auth & DB | Firebase Auth + Firestore |
| Weather | Open-Meteo API (free) |

## Setup

### Recommendation Engine (Streamlit Demo)

```bash
cd Svibe_PoC
python -m venv venv
source venv/bin/activate
pip install -r requirements.txt
streamlit run app.py
```

> Model weights (`.pth`) are not included in the repo due to size. Place `compatibility_model.pth` in `data/polyvore_disjoint/`.

### Flutter App

```bash
cd svibe_app
flutter pub get
flutter run
```

### Backend

```bash
cd svibe_backend
pip install -r requirements.txt
python main.py  # runs on port 8000
```

## Model Performance

| Metric | Score |
|--------|-------|
| CPA (Compatibility Prediction Accuracy) | 75.40% |
| FITB (Fill-in-the-Blank) | 67.60% |

## License

This project is part of a capstone project at KMUTT.
