# Layer 3 Context Tuning Log
**วันที่: 17 ธันวาคม 2026**

## สรุป
ทดสอบ recommendation ทุก combination ของ weather × occasion (20 combos: 4 weathers × 5 occasions) แล้วปรับ rule-based penalties ใน `Core/layer3_context.py` ทั้งหมด 3 รอบ

## ผลลัพธ์

| รอบ | Violations | หมายเหตุ |
|-----|-----------|----------|
| **Round 1** | 71 | ก่อนปรับ — มี false positive เยอะ |
| **Round 2** | 33 | หลังแก้ sleeve false positives + เพิ่ม penalties |
| **Round 3** | 12 | หลังลด confidence threshold + เพิ่ม sport penalty |
| **Round 4** | 0 | หลังแก้ formal_event parity + long_sleeve+outerwear + cold weather tuning + outfit coherence |

## Round 4 — สิ่งที่แก้เพิ่ม

### ปัญหาที่ 1: formal_event ต้องเข้มเท่า work
- ทุก penalty table ตอนนี้ formal_event >= work ทุกตัว
- เพิ่ม: sneakers+work, jeans+work, sandals+SUBTYPE_OCCASION_BLOCK ครบ
- เพิ่ม: sandals+date, flats+formal_event/business/work
- Shorts penalties เพิ่ม: work -30, formal -40, business -35
- Sleeveless penalties เพิ่ม: work -25, formal -25, business -20

### ปัญหาที่ 2: Long sleeve + outerwear = ห้ามเด็ดขาด (ยกเว้น cold)
- เพิ่ม penalty จาก -8 เป็น **-30** (เฉพาะ hot/warm/mild)
- Heavy top + outerwear: จาก -15 เป็น **-20** (เฉพาะ hot/warm/mild)
- Cold weather: ยอมให้ long_sleeve + outerwear เพราะ layering เป็นเรื่องปกติในอากาศหนาว

### ปัญหาที่ 3: Cold weather ต้องมี outerwear/boots
- เพิ่ม: outerwear bonus ใน cold = **+10**
- เพิ่ม: boots+cold = **+8**, beanie+cold = **+5**
- เพิ่ม: heavy+cold จาก +10 เป็น **+15**
- เพิ่ม: light+cold จาก -12 เป็น **-15**, medium+cold จาก -3 เป็น **-5**
- เพิ่ม: sleeveless+cold = **-25**, short_sleeve+cold = **-8**
- เพิ่ม: sandals+cold = **-25**, shorts+cold = **-25**

### เพิ่มใหม่: Outfit Coherence Penalties
- Tie without business/formal top: **-20**
- Formal top + sport bottom (or vice versa): **-20**
- Sunglasses in cold: **-10**

### เพิ่มใหม่: coherence_delta
- เพิ่ม `coherence_delta` เป็น field ใหม่ใน `process_layer3()` output
- อัพเดท `layer4_ranking.py` → `calculate_raw_composite_score()` รับ `coherence_delta`
- อัพเดท `recommend.py` → ส่ง `coherence_delta` ไปให้ layer4

## Sanity Checks ✅
- Cold+casual: 5/5 มี outerwear
- Cold+casual: มี boots
- Hot+casual: 0/5 มี outerwear  
- Sport: 0 formal/business core items
- Formal: ไม่มี sandals/sneakers/shorts

## สิ่งที่เพิ่ม/แก้ไข

### 1. CLIP Zero-Shot Classification (inventory.json)
- **รองเท้า (83 ตัว)**: แยกเป็น sandals/boots/flats/loafers/sneakers/heels → เซฟ `sub_type`
- **กางเกง (88 ตัว)**: แยกเป็น shorts/jeans/long pants/skirt/dress pants → เซฟ `sub_type`
- **หมวก (7 ตัว)**: แยกเป็น beanie/bucket hat/sun hat/beret → เซฟ `sub_type`

### 2. Weather Rules เพิ่มใหม่

```python
# แขนยาวในอากาศร้อน
SLEEVE_WEATHER_PENALTIES = {
    ("long_sleeve", "hot"):  -18.0,  # เดิม 0
    ("long_sleeve", "warm"): -5.0,   # เดิม 0
}

# Scarf block
CATEGORY_WEATHER_BLOCK = {
    ("scarf", "hot"):  -40.0,
    ("scarf", "warm"): -35.0,  # ปรับจาก -25
    ("scarf", "mild"): -8.0,   # ปรับจาก -5
}

# Beanie + Boots block
SUBTYPE_WEATHER_BLOCK = {
    ("beanie", "hot"):  -40.0,
    ("beanie", "warm"): -30.0,
    ("beanie", "mild"): -10.0,
    ("boots",  "hot"):  -15.0,  # ใหม่
}

# Heavy warmth ปรับแรงขึ้น
("heavy", "hot"):  -20.0  # เดิม -15
("heavy", "warm"): -8.0   # เดิม -5

# Outerwear layering ปรับแรงขึ้น
hot:  -35.0  # เดิม -30
warm: -20.0  # เดิม -15
# + heavy top + outerwear: อีก -15
# + long_sleeve top + outerwear: อีก -8
```

### 3. Occasion Rules เพิ่มใหม่

```python
# Sub-type occasion blocking (ใหม่ทั้งหมด)
SUBTYPE_OCCASION_BLOCK = {
    ("shorts",   "work"):         -25.0,
    ("shorts",   "formal_event"): -35.0,
    ("shorts",   "business"):     -30.0,
    ("skirt",    "sport"):        -20.0,
    ("jeans",    "formal_event"): -15.0,
    ("sneakers", "formal_event"): -20.0,
}

# Sandals penalty ปรับแรงขึ้น
"work": -30.0        # เดิม -15
"formal_event": -40.0  # เดิม -25
"business": -35.0     # เดิม -20

# Sleeveless penalty ปรับแรงขึ้น
("sleeveless", "work"):         -15.0  # เดิม -8
("sleeveless", "formal_event"): -22.0  # เดิม -12

# Slot-specific formality (ใหม่)
("shoes",  "casual", "work"):         -12.0
("shoes",  "casual", "formal_event"): -20.0
("shoes",  "sport",  "work"):         -18.0
("shoes",  "sport",  "formal_event"): -25.0
("bottom", "casual", "work"):         -10.0
("bottom", "casual", "formal_event"): -18.0
("bottom", "sport",  "work"):         -15.0
("bottom", "sport",  "formal_event"): -22.0
("bag",    "sport",  "work"):         -10.0
("bag",    "sport",  "formal_event"): -15.0

# Sport formality ปรับ
("sport", "work"): -25.0  # เดิม -20
```

### 4. Bug Fixes
- **Sleeve false positives**: เพิ่ม `CLOTHING_SLOTS` set → sleeve penalties ใช้เฉพาะกับ top/bottom/all-body/outerwear ไม่ใช้กับ accessories/bags/jewellery ที่ไม่มีแขน
- **Confidence threshold**: เพิ่ม `CONFIDENCE_THRESHOLDS` dict → ลด threshold ของ `sleeve_length` จาก 0.35 เป็น 0.30 เพราะ CLIP ให้ confidence ต่ำสำหรับ all-body items (0.34)

## ตัวอย่างผลลัพธ์ที่ดี

### Hot + Casual
- เสื้อเบา + กางเกงเบา + หมวกกันแดด ✅
- ไม่มี outerwear, scarf, beanie, boots ✅

### Cold + Casual  
- All-body + outerwear + scarf + รองเท้าปิด ✅
- มี layering เหมาะกับอากาศหนาว ✅

### Work
- ไม่มี sandals, shorts, sport items ✅
- เน้น business/smart_casual formality ✅

### Formal Event
- ไม่มี jeans, sneakers, sandals, shorts ✅
- เน้น formal/business formality ✅
