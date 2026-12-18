import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../services/api_service.dart';

class StylingLoadingScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? checkinData;
  const StylingLoadingScreen({super.key, this.checkinData});

  @override
  ConsumerState<StylingLoadingScreen> createState() => _StylingLoadingScreenState();
}

class _StylingLoadingScreenState extends ConsumerState<StylingLoadingScreen> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  final _api = ApiService();

  static const _labels = [
    'Reading your style DNA',
    'Scanning wardrobe',
    'Matching colors',
    'Ranking outfits',
    'Almost there...',
  ];
  int _labelIdx = 0;
  Timer? _labelTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    _labelTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (mounted) setState(() => _labelIdx = (_labelIdx + 1) % _labels.length);
    });
    _fetchOutfits();
  }

  Future<void> _fetchOutfits() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final occasion = (widget.checkinData?['where'] as String?) ?? 'casual';
      final result = await _api.getRecommendations(
        userId: user.uid,
        occasion: occasion,
        topK: 5,
      );
      if (mounted) {
        context.pushReplacement('/swipe', extra: result['outfits']);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load outfits: $e')));
        context.pop();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _labelTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [SvibeColors.pink, SvibeColors.pinkDark],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, child) {
                    return Transform.rotate(
                      angle: _ctrl.value * 2 * pi,
                      child: child,
                    );
                  },
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: SvibeColors.white.withValues(alpha: 0.3), width: 3),
                    ),
                    child: const Icon(Icons.checkroom, color: SvibeColors.white, size: 36),
                  ),
                ),
                const SizedBox(height: 32),
                Text('Styling your look',
                    style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  child: Text(
                    _labels[_labelIdx],
                    key: ValueKey(_labelIdx),
                    style: GoogleFonts.poppins(color: SvibeColors.white.withValues(alpha: 0.8), fontSize: 14),
                  ),
                ),
                const SizedBox(height: 40),
                SizedBox(
                  width: 200,
                  child: LinearProgressIndicator(
                    backgroundColor: SvibeColors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation(SvibeColors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
