# Svibe: Proactive Personal Fashion Recommendation
## Progress Update — December 2026

---

## 1. Project Overview

Svibe เป็น **Proactive Fashion Recommendation System** ที่แนะนำชุดแต่งกายให้ผู้ใช้แบบอัตโนมัติโดยไม่ต้องตอบคำถาม — ระบบใช้ข้อมูลจาก Calendar, สภาพอากาศ, และประวัติการแต่งกายเพื่อสร้าง outfit recommendation ที่เหมาะกับวันนั้นๆ

**Tech Stack:** Python 3.12, PyTorch (MPS/Apple Silicon), OpenCLIP ViT-B/32, Streamlit

---

## 2. Data Pipeline

### 2.1 Training Dataset — Polyvore Outfits (Disjoint)

| รายละเอียด | จำนวน |
|---|---|
| Total items | 175,485 |
| Total outfits (curated sets) | 35,140 |
| Categories | 11 หมวดหมู่ |

**11 หมวดหมู่ (Categories):**

| Category | จำนวน items |
|---|---|
| shoes | 33,069 |
| bags | 29,516 |
| jewellery | 27,790 |
| tops | 21,825 |
| bottoms | 19,696 |
| all-body (dresses) | 13,032 |
| outerwear | 11,124 |
| sunglasses | 8,113 |
| accessories | 4,253 |
| hats | 4,132 |
| scarves | 2,935 |

**Dataset Split (Disjoint):** Train / Valid / Test — ไม่มี item ซ้ำกันข้ามชุด เพื่อวัดผล generalization ที่แท้จริง

### 2.2 User Wardrobe (Real Clothes)

ถ่ายรูปเสื้อผ้าจริงของผู้ใช้ **62 ชิ้น** แบ่งเป็น:

| Category | จำนวน |
|---|---|
| tops | 21 |
| bottoms | 15 |
| watches | 6 |
| scarves | 5 |
| sunglasses | 5 |
| shoes | 4 |
| bags | 2 |
| hats | 2 |
| outerwear | 1 |
| belts | 1 |

### 2.3 Background Removal

ใช้ **rembg** (BRIA-RMBG-2.0) ลบพื้นหลังรูปเสื้อผ้าจริงทั้ง 62 ชิ้น → ได้ภาพพื้นหลังโปร่งใส ช่วยให้ model focus ที่ตัวเสื้อผ้า ไม่ถูก distract จากพื้นหลัง (พื้น, ผนัง, ไม้แขวน)

- Input: ภาพถ่ายจากกล้องมือถือ (พื้นหลังต่างๆ)
- Output: PNG พื้นหลังโปร่งใส
- ทุก item ผ่าน nobg สำเร็จ 62/62 (100%)

---

## 3. Model Architecture

### 3.1 Backbone — OpenCLIP ViT-B/32

| Component | Detail |
|---|---|
| Model | ViT-B/32 (Vision Transformer) |
| Pre-trained on | LAION-2B (laion2b_s34b_b79k) — 2 billion image-text pairs |
| Input size | 224 × 224 px |
| Backbone output dim | 512 |

### 3.2 Projection Head (Trainable)

```
Linear(512 → 256) → ReLU → Dropout(0.3) → Linear(256 → 128)
```

Output: **128-dim embedding** ต่อ item — ใช้วัด compatibility ระหว่างคู่ clothing items

### 3.3 Freeze Strategy — Partial Freeze

- Freeze ทั้ง backbone ยกเว้น **last 2 transformer blocks**
- Trainable parameters: **16.3%** ของทั้งหมด
- เหตุผล: ประหยัด compute แต่ยัง fine-tune visual features ระดับสูงได้

### 3.4 Loss Function — Triplet Margin Loss

```
L = max(0, d(anchor, positive) - d(anchor, negative) + margin)
```

- **Anchor + Positive:** items จาก outfit เดียวกัน (compatible)
- **Negative:** item จาก outfit อื่น (incompatible)
- **Margin:** 0.3
- **Distance:** Euclidean distance ใน 128-dim space

### 3.5 Training — 2-Phase Strategy

| Phase | Epochs | Negative Mining | หมายเหตุ |
|---|---|---|---|
| Warm-up | 2 | Random negatives | สร้าง embedding space เบื้องต้น |
| Semi-hard Mining | 10 | Semi-hard negatives | เลือก negative ที่ท้าทายพอดี |

**Semi-hard negative:** item ที่ model คิดว่าใกล้ anchor แต่จริงๆ incompatible → ฝึก model ให้แยกแยะดีขึ้น

**Training Results:**
- Best loss: **0.1999** (Mining Epoch 2)
- Checkpoint size: 335.8 MB

---

## 4. Evaluation Results

| Metric | Validation Set | Test Set |
|---|---|---|
| **CPA** (Compatibility Prediction Accuracy) | **79.50%** | **75.40%** |
| **FITB** (Fill-in-the-Blank Accuracy) | **70.00%** | **67.60%** |

- **CPA:** ให้คู่ item มา ทายได้ถูกไหมว่า compatible หรือไม่
- **FITB:** ให้ outfit ที่ขาด 1 ชิ้น + ตัวเลือก 4 ตัว → ทายถูกว่าชิ้นไหนเข้ากัน

Test set ต่ำกว่า Validation เล็กน้อย (~4%) ซึ่งเป็นปกติ — แสดงว่า model generalize ได้ดี ไม่ overfit

---

## 5. Five-Layer Recommendation Pipeline

### 14 Outfit Slots

ระบบรองรับ **14 slots** ต่อ 1 outfit:

> top, bottom, all-body, outerwear, shoes, bag, hat, jewellery, sunglasses, scarf, belt, watch, tie, accessory

Required: **(top + bottom) OR all-body** — ที่เหลือเป็น optional

---

### Layer 1 — Visual Compatibility (L1)

**หน้าที่:** คำนวณคะแนนความเข้ากันของ items ทุกคู่ใน outfit

- สุ่มสร้าง candidate outfits จาก wardrobe ของผู้ใช้
- คำนวณ **average pairwise compatibility** ทุกคู่ item ใน outfit
- ใช้ trained CompatibilityNet ที่ fine-tune บน Polyvore dataset
- Output: base_score (0–100)

---

### Layer 2 — Personalisation & Preference (L2)

**หน้าที่:** ปรับคะแนนตาม personal color + ประวัติการปัด

**2a. Personal Color Analysis:**
- วิเคราะห์ selfie ผู้ใช้ → ตรวจจับสีผิว (OpenCV HSV masking)
- แปลงเป็น CIE-Lab color space → วัด undertone (warm/cool)
- กำหนด Season: **Spring / Summer / Autumn / Winter**
- ผลลัพธ์ผู้ใช้: **True Autumn** (warm undertone, deep depth, confidence 79%)
- แต่ละ Season มี best_colors + avoid_colors → เทียบกับ dominant colors ของเสื้อผ้า
- เสื้อผ้าที่สีตรงกับ palette ได้ boost, สีที่ไม่เข้ากันถูกลดคะแนน

**2b. Swipe History:**
- เก็บ like/skip ratio ต่อ item
- Item ที่ถูก like บ่อย → boost สูงสุด +3.0
- Item ที่ถูก skip บ่อย → penalty สูงสุด -2.0

---

### Clothing Attribute Extraction (ป้อนข้อมูลให้ L3)

**หน้าที่:** วิเคราะห์รูปเสื้อผ้าแต่ละชิ้นเพื่อดึง attribute อัตโนมัติ — ไม่ต้อง label เอง

**วิธีการ:** ใช้ **OpenCLIP ViT-B/32 Zero-Shot Classification** กับ fashion-specific prompts

```
รูปเสื้อ → CLIP encode image
         → เทียบ cosine similarity กับ text prompts
         → softmax → ได้ probability distribution
```

**Attributes ที่ extract:**

| Attribute | Labels | ตัวอย่าง Prompt |
|---|---|---|
| **Warmth** | light / medium / heavy | "a thin lightweight summer garment" vs "a thick heavy winter coat" |
| **Formality** | casual / smart_casual / business / formal / sport | "casual streetwear clothing" vs "formal business attire" |
| **Sleeve Length** | sleeveless / short_sleeve / long_sleeve | "a sleeveless top" vs "a long sleeve shirt" |

**Sub-type Detection & Formality Capping:**
- กางเกงขาสั้น (shorts) → formality ถูก cap ไว้ที่ casual เสมอ
- รองเท้าแตะ (sandals) → formality ถูก cap ไว้ที่ casual เสมอ
- ป้องกันกางเกงขาสั้นหรือรองเท้าแตะหลุดเข้าไปในชุด formal

**ผลลัพธ์:** Confidence สูง **50-99%** (เทียบกับ generic CLIP ที่ได้แค่ 20-35%)

ตัวอย่างผลจริง:
- T05 (เสื้อกีฬา) → sport 97%, light 64%, short_sleeve 99%
- Out01 (jacket) → heavy 97%, sport 85%, long_sleeve
- S01 (รองเท้าแตะ) → sandals → formality capped เป็น casual
- B03 (กางเกงขาสั้น) → shorts → formality capped เป็น casual

---

### Layer 3 — Contextual Filtering (L3)

**หน้าที่:** ปรับคะแนนตามบริบทของวัน — ใช้ attributes จาก Attribute Extractor

**3a. Weather (สภาพอากาศ):**
- ดึงข้อมูลจาก **Open-Meteo API** (ฟรี, ไม่ต้อง API key)
- แบ่ง 4 ระดับ: hot (>32°C), warm (24–32°C), mild (15–24°C), cold (<15°C)
- เสื้อผ้าที่ warmth เหมาะกับสภาพอากาศได้ boost, ไม่เหมาะถูกลดคะแนน

**3b. Occasion (โอกาส):**
- รองรับ: work, casual, date_night, formal_event, sport
- วัน Weekday → default เป็น work, Weekend → casual
- เสื้อผ้าที่ formality ตรงกับโอกาสได้ boost

**3c. Calendar Events:**
- ถ้าเชื่อมต่อ calendar → ดึง event ของวัน → ปรับ formality ตาม event ที่สำคัญที่สุด
- เช่น มี "Board Meeting" → เพิ่มคะแนน formal wear

**3d. Layering Rule:**
- outerwear + อากาศร้อน → penalty **-20** (extra -5 ถ้า top เป็น long_sleeve)
- outerwear + อากาศอุ่น → penalty **-12** (extra -5 ถ้า top เป็น long_sleeve)
- outerwear + อากาศอบอุ่น → penalty **-3**
- อากาศหนาว → ไม่มี penalty (ใส่ซ้อนสมเหตุสมผล)

**3e. Sub-type Penalties:**
- กางเกงขาสั้น (shorts) ใน work/formal/business/date → penalty **-8 ถึง -25**
- รองเท้าแตะ (sandals) ใน work/formal/business/date → penalty **-10 ถึง -25**
- ใช้ sub_type จาก attribute extraction ตรวจจับอัตโนมัติ

---

### Layer 4 — Ranking & Wardrobe Heuristics (L4)

**หน้าที่:** จัดลำดับโดยคำนึงถึงความยั่งยืนของ wardrobe

| Heuristic | เงื่อนไข | ผล |
|---|---|---|
| **Deadstock Revival** | ไม่ใส่ ≥ 45 วัน | Boost ให้ใส่บ่อยขึ้น |
| **Recency Penalty** | ใส่ภายใน 2–5 วันที่ผ่านมา | ลดคะแนน ไม่ซ้ำชุด |
| **Capsule Diversity** | item ซ้ำกันในหลาย outfits | จำกัดไม่ให้ item เดียวครอง recommendation ทั้งหมด |

---

### Layer 5 — Feedback Loop (L5)

**หน้าที่:** Closed-loop learning จากการใช้งานจริง

**Actions ที่เก็บ:**
| Action | ความหมาย | ผลต่อคะแนน |
|---|---|---|
| **Like** (Save) | ชอบ outfit นี้ | เพิ่ม like count ของทุก item ใน outfit |
| **Skip** | ไม่สนใจ | เพิ่ม skip count |
| **Wear Confirm** | ใส่จริงวันนี้ | บันทึก wear_history + วันที่ |

ทุก feedback ถูกบันทึกลง `user_database.json` และมีผลต่อ recommendation ครั้งถัดไปทันที

---

## 6. End-to-End Demo Flow

```
1. เปิด Streamlit app
2. เลือก Occasion + Weather (หรือ auto)
3. กด "Get Recommendations"
4. ระบบรัน pipeline L1→L2→L3→L4
5. แสดง Top-K outfits พร้อมรูปเสื้อผ้าจริง + คะแนนแต่ละ layer
6. ผู้ใช้ Like / Skip / Wear → L5 บันทึก feedback
7. กด Recommend ใหม่ → คะแนนเปลี่ยนตาม feedback
```

**รันคำสั่ง:** `streamlit run app.py`

---

## 7. Key Results Summary

| ด้าน | ผลลัพธ์ |
|---|---|
| Training data | 175,485 items, 35,140 outfits, 11 categories |
| Model | OpenCLIP ViT-B/32 + Projection Head (128-dim) |
| Test CPA | 75.40% |
| Test FITB | 67.60% |
| Personal Color | True Autumn (79% confidence) |
| User wardrobe | 62 items, 10 categories, 100% background removed |
| Attribute Extraction | CLIP zero-shot, confidence 50-99%, sub-type capping |
| Sub-type Penalties | shorts/sandals penalty ใน work/formal (-8 ถึง -25) |
| Weather API | Open-Meteo (real-time, free) |
| Outfit slots | 14 slots (multi-piece outfits) |
| Layering rules | outerwear + ร้อน = -20, + อุ่น = -12, extra -5 ถ้า long_sleeve |
| Feedback loop | Like/Skip/Wear → ส่งผลต่อ recommendation ทันที |
| Demo | Streamlit web app, end-to-end pipeline ทำงานครบ 5 layers |

---

## 8. Next Steps

- [ ] Flutter mobile app (production UI ตาม Figma design)
- [ ] Google Calendar integration (real API)
- [ ] Proactive push notification — แนะนำชุดก่อนออกจากบ้าน
- [ ] Wardrobe photo upload flow ใน app
- [ ] A/B testing ระหว่าง recommendation strategies
