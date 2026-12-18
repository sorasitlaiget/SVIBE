import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../services/api_service.dart';
import '../../providers/wardrobe_provider.dart';

class SwipeScreen extends ConsumerStatefulWidget {
  final List<dynamic>? outfits;
  const SwipeScreen({super.key, this.outfits});

  @override
  ConsumerState<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends ConsumerState<SwipeScreen> {
  late List<Map<String, dynamic>> _outfits;
  int _current = 0;
  final _api = ApiService();
  Offset _dragOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    _outfits = (widget.outfits ?? []).cast<Map<String, dynamic>>();
  }

  void _onSwipe(String action) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _current >= _outfits.length) return;

    final outfit = _outfits[_current];
    final slots = (outfit['slots'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())) ?? {};

    try {
      await _api.sendFeedback(userId: user.uid, outfitSlots: slots, action: action);
    } catch (_) {}

    if (action == 'save') {
      final service = ref.read(firestoreServiceProvider);
      await service.saveOutfit(user.uid, 'outfit_${DateTime.now().millisecondsSinceEpoch}', outfit);
    }

    setState(() {
      _current++;
      _dragOffset = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_outfits.isEmpty || _current >= _outfits.length) {
      return _buildEmpty();
    }

    final outfit = _outfits[_current];
    final slots = outfit['slots'] as Map<String, dynamic>? ?? {};
    final scores = outfit['scores'] as Map<String, dynamic>? ?? {};

    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  GestureDetector(onTap: () => context.pop(), child: const Icon(Icons.close, color: SvibeColors.white)),
                  const Spacer(),
                  if (outfit['sponsored'] == true)
                    Text('Sponsored', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12))
                  else
                    Text('${_current + 1} / ${_outfits.length}',
                        style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 14)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GestureDetector(
                onPanStart: (_) {},
                onPanUpdate: (d) => setState(() => _dragOffset += d.delta),
                onPanEnd: (_) {
                  if (_dragOffset.dx > 100) {
                    _onSwipe('wear');
                  } else if (_dragOffset.dx < -100) {
                    _onSwipe('skip');
                  } else if (_dragOffset.dy < -100) {
                    _onSwipe('save');
                  } else {
                    setState(() => _dragOffset = Offset.zero);
                  }
                },
                child: Transform.translate(
                  offset: _dragOffset,
                  child: Transform.rotate(
                    angle: _dragOffset.dx * 0.001,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        color: SvibeColors.white,
                        borderRadius: BorderRadius.circular(SvibeRadius.card),
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: outfit['sponsored'] == true
                            ? _sponsoredContent(outfit)
                            : _outfitContent(slots, scores),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _actionBtn(Icons.close, Colors.red, () => _onSwipe('skip')),
                  _actionBtn(Icons.bookmark_outline, SvibeColors.pink, () => _onSwipe('save')),
                  _actionBtn(Icons.check, Colors.green, () => _onSwipe('wear')),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Swipe right = Wear  •  Left = Skip  •  Up = Save',
                  style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _outfitContent(Map<String, dynamic> slots, Map<String, dynamic> scores) {
    return Column(
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: slots.entries.map((e) => _slotItem(e.key, e.value.toString())).toList(),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _scoreBadge('L1', scores['L1_color']),
            _scoreBadge('L2', scores['L2_compat']),
            _scoreBadge('L3', scores['L3_occasion']),
            _scoreBadge('L4', scores['L4_weather']),
          ],
        ),
        const SizedBox(height: 12),
        if (_dragOffset.dx > 50)
          Text('WEAR IT', style: GoogleFonts.poppins(color: Colors.green, fontSize: 18, fontWeight: FontWeight.w700))
        else if (_dragOffset.dx < -50)
          Text('SKIP', style: GoogleFonts.poppins(color: Colors.red, fontSize: 18, fontWeight: FontWeight.w700))
        else if (_dragOffset.dy < -50)
          Text('SAVE', style: GoogleFonts.poppins(color: SvibeColors.pink, fontSize: 18, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _sponsoredContent(Map<String, dynamic> outfit) {
    final brand = outfit['brand'] as String? ?? 'Partner';
    final closetItem = outfit['closet_item'] as String? ?? 'Your item';
    final partnerItem = outfit['partner_item'] as String? ?? 'Partner item';
    final price = outfit['price'] as String? ?? '';
    final gap = outfit['wardrobe_gap'] as String? ?? '';
    final palette = outfit['palette_note'] as String? ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: SvibeColors.ink, borderRadius: BorderRadius.circular(6)),
          child: Text('Sponsored · $brand',
              style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 10, fontWeight: FontWeight.w500)),
        ),
        const SizedBox(height: 10),
        if (gap.isNotEmpty)
          Text('Wardrobe gap: $gap', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12)),
        if (palette.isNotEmpty)
          Text(palette, style: GoogleFonts.poppins(color: SvibeColors.pink, fontSize: 12, fontWeight: FontWeight.w500)),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  Text('FROM YOUR CLOSET', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 9, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                  const SizedBox(height: 6),
                  Container(
                    height: 120,
                    decoration: BoxDecoration(color: SvibeColors.productBg, borderRadius: BorderRadius.circular(SvibeRadius.image)),
                    child: const Center(child: Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 36)),
                  ),
                  const SizedBox(height: 4),
                  Text(closetItem, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(color: SvibeColors.chipGrey, shape: BoxShape.circle),
                child: const Icon(Icons.add, color: SvibeColors.textSecondary, size: 16),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Text('PARTNER PICK', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 9, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                  const SizedBox(height: 6),
                  Container(
                    height: 120,
                    decoration: BoxDecoration(color: SvibeColors.productBg, borderRadius: BorderRadius.circular(SvibeRadius.image)),
                    child: const Center(child: Icon(Icons.shopping_bag, color: SvibeColors.textSecondary, size: 36)),
                  ),
                  const SizedBox(height: 4),
                  Text(partnerItem, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 11, fontWeight: FontWeight.w600)),
                  if (price.isNotEmpty)
                    Text(price, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Opening $brand store...'), duration: const Duration(seconds: 2)),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: SvibeColors.ink,
              foregroundColor: SvibeColors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
            ),
            child: Text('Shop at $brand →', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text('Sponsored · Svibe may earn a commission',
              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 9)),
        ),
      ],
    );
  }

  Widget _slotItem(String slot, String itemId) {
    return Container(
      width: 80,
      height: 100,
      decoration: BoxDecoration(
        color: SvibeColors.productBg,
        borderRadius: BorderRadius.circular(SvibeRadius.image),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 28),
          const SizedBox(height: 4),
          Text(slot, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 9, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _scoreBadge(String label, dynamic score) {
    final val = (score is num) ? score.toDouble() : 0.0;
    return Column(
      children: [
        Text(label, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10)),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: val > 0.7 ? SvibeColors.webGreenLight : val > 0.4 ? SvibeColors.webOrangeLight : SvibeColors.chipGrey,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text('${(val * 100).toInt()}%',
              style: GoogleFonts.poppins(
                  color: val > 0.7 ? SvibeColors.webGreen : val > 0.4 ? SvibeColors.webOrange : SvibeColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _actionBtn(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: SvibeColors.white,
          border: Border.all(color: color.withValues(alpha: 0.3), width: 2),
        ),
        child: Icon(icon, color: color, size: 28),
      ),
    );
  }

  Widget _buildEmpty() {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle_outline, color: SvibeColors.pink, size: 64),
              const SizedBox(height: 16),
              Text("You've seen all outfits!",
                  style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => context.go('/home'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: SvibeColors.pink,
                  foregroundColor: SvibeColors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                ),
                child: Text('Back to home', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
