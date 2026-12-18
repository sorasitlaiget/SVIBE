# Svibe Progress Summary
**Updated: 16 December 2026**

---

## Backend (FastAPI)

### Done
- **`/api/v1/health`** — Health check endpoint
- **`/api/v1/recommend`** — Outfit recommendation (CLIP-based ranking)
- **`/api/v1/process-image`** — Remove background + extract dominant colors + classify attributes (warmth, formality, sleeve_length, sub_type) + generate CLIP embedding
- **`/api/v1/feedback`** — User feedback collection (like/dislike/skip)
- **`/api/v1/analyze-color`** — Personal color analysis via selfie (CLIP zero-shot: Spring/Summer/Autumn/Winter)

### Model
- **OpenCLIP ViT-B/32** (laion2b_s34b_b79k) backbone
- CPA = 75.40%, FITB = 67.60%
- Runs on: `/Users/natsorasit/Desktop/Svibe/Svibe_PoC/venv/bin/python main.py` (port 8000)

### Pending
- Deploy backend to cloud (currently localhost only)

---

## Frontend (Flutter)

### Done

#### Auth
- Email/Password sign up & login
- Google Sign In (code complete, Firebase config done)
  - iOS: REVERSED_CLIENT_ID in Info.plist
  - Android: SHA-1 fingerprint in google-services.json
- Sign out (clears both Firebase Auth + Google)

#### Onboarding Flow
- **Register** -> **Profile Setup** (name, gender, style prefs) -> **Personal Color** (selfie -> backend analyze-color) -> **Add First Pieces** (camera) -> **Home**
- Returning users -> straight to Home

#### Home Screen
- Dynamic greeting (morning/afternoon/evening)
- Today's outfit card (pulls from recommendation API)
- Weather widget placeholder
- Quick actions (closet, camera, check-in)

#### Wardrobe (My Closet)
- Grid view with category filter tabs (All, tops, bottoms, outerwear, etc.)
- Item cards show nobg image from Firebase Storage URL
- Tap item -> Item Detail screen
- Item Detail: shows image, attributes (warmth, formality, sleeve), dominant colors, wear stats, delete button

#### Camera / Add Piece
- Pick image from camera or gallery
- Category selector (dropdown)
- Sends to backend `/process-image` -> shows review screen
- Review screen: raw vs nobg comparison, detected attributes, dominant color circles
- Confirm -> uploads raw.jpg + nobg.png to Firebase Storage -> saves ClothingItem to Firestore

#### Swipe / Outfit Screen
- Outfit card display
- Like / Skip / Dislike buttons -> sends feedback to backend
- Shop button (placeholder snackbar)

#### Check-in & Plan Screens
- UI built, connected to Firestore

#### Profile Screen
- Display user info from Firestore
- Edit profile

### Tech Stack
- Flutter 3.38.9, Dart 3.10.8
- Riverpod (state), GoRouter (routing), Dio (HTTP)
- Firebase Auth, Firestore (asia-southeast3), Storage
- Google Fonts: Poppins
- Brand: Ink #0A0909, Pink #FF63D0, Pink Dark #C2128C, Pink Light #FFEAF8

---

## Current Blocker

### Firebase Storage requires Blaze plan
- **Status:** Code is ready, but Firebase Storage won't work on Spark (free) plan
- **Impact:** "Add to Closet" will fail with error when saving images
- **Solution:** Upgrade to Blaze plan (free tier: 5GB storage, 1GB/day download, 20K uploads/day — practically free for capstone usage, the 900 THB is just a temporary hold)
- **Workaround tried:** Storing base64 in Firestore -> app crashed due to memory (large PNG images)
- **Decision:** Reverted to standard Firebase Storage, will upgrade when budget allows

---

## What Works Right Now (without Blaze)
- Auth (email + Google sign in)
- Onboarding flow (profile setup, personal color analysis with backend)
- Wardrobe browsing (empty state UI, category tabs)
- Camera flow up to review screen (process image works via backend)
- Home screen, swipe screen, check-in, plan, profile
- Backend all endpoints functional on localhost

## What Doesn't Work Yet
- Saving clothing items (needs Firebase Storage = Blaze plan)
- Wardrobe display of saved items (no items can be saved yet)
- Outfit recommendations with real wardrobe data (depends on saved items)
- Backend not deployed to cloud (localhost only)
