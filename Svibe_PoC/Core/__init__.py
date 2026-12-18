"""
Svibe Core — Fashion Recommendation Engine
===========================================
5-Layer architecture for proactive personal fashion recommendation.

Layers:
  1. Vision      — OpenCLIP visual compatibility (Triplet Loss fine-tuned)
  2. Preference  — Personal color analysis + interaction history
  3. Context     — Weather, occasion, and calendar filtering
  4. Ranking     — Deadstock Revival + Recency Penalty + diversity
  5. Feedback    — Closed-loop preference learning from swipe/wear signals
"""

__version__ = "1.0.0"

from Core.recommend import recommend
