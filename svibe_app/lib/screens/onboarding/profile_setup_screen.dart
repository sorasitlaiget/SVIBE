import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/user_profile.dart';
import '../../providers/wardrobe_provider.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  int _step = 0;
  String? _selectedStyle;
  String? _selectedWeek;
  final Set<String> _selectedGoals = {};

  static const _styles = [
    {'key': 'casual_minimalist', 'title': 'Casual Minimalist', 'sub': 'Clean basics'},
    {'key': 'smart_casual', 'title': 'Smart Casual & Modern', 'sub': 'Modern cuts'},
    {'key': 'streetwear', 'title': 'Streetwear & Trendy', 'sub': 'Bold prints'},
    {'key': 'classic_elegant', 'title': 'Classic Elegant', 'sub': 'Timeless'},
    {'key': 'exploring', 'title': 'Still Exploring', 'sub': "We'll learn as you swipe"},
  ];

  static const _weeks = [
    {'key': 'corporate', 'title': 'Strict Corporate Formal', 'sub': 'Suits, Mon–Fri'},
    {'key': 'smart_casual', 'title': 'Flexible Smart Casual', 'sub': 'Dress up or down'},
    {'key': 'casual_remote', 'title': 'Fully Casual / Remote', 'sub': 'Comfort first'},
    {'key': 'mixed', 'title': 'Mixed & Dynamic', 'sub': 'Follows your calendar'},
  ];

  static const _goals = [
    {'key': 'save_time', 'title': 'Save time deciding outfits', 'sub': 'One swipe, done'},
    {'key': 'deadstock', 'title': 'Wear unused clothes', 'sub': 'Wear what you forgot'},
    {'key': 'elevate', 'title': 'Elevate my daily look', 'sub': 'Stronger looks'},
    {'key': 'color', 'title': 'Better color matching', 'sub': 'Palette-true'},
  ];

  void _next() {
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _save();
    }
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final service = ref.read(firestoreServiceProvider);
    await service.saveProfile(UserProfile(
      uid: user.uid,
      displayName: user.displayName,
      photoUrl: user.photoURL,
      preferences: {
        'style': _selectedStyle,
        'week': _selectedWeek,
        'goals': _selectedGoals.toList(),
        'onboardingDone': true,
      },
    ));
    if (mounted) context.go('/personal-color');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  Text('S V I B E',
                      style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 4)),
                  const Spacer(),
                  Text('${_step + 1} / 3', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 14)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Row(
                children: List.generate(3, (i) => Expanded(
                  child: Container(
                    height: 3,
                    margin: EdgeInsets.only(right: i < 2 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: i <= _step ? SvibeColors.pink : SvibeColors.textSecondary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                )),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: SvibeColors.pink, borderRadius: BorderRadius.circular(6)),
                  child: Text('SET UP YOUR PROFILE',
                      style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _step == 0
                      ? 'Which best describes\nyour personal style?'
                      : _step == 1
                          ? 'What does your typical\nweek look like?'
                          : "What's your main goal\nwith Svibe?",
                  style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 22, fontWeight: FontWeight.w700, height: 1.2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _step == 0
                    ? _buildGrid(_styles, _selectedStyle, (k) => setState(() => _selectedStyle = k))
                    : _step == 1
                        ? _buildGrid(_weeks, _selectedWeek, (k) => setState(() => _selectedWeek = k))
                        : _buildMultiSelect(_goals),
              ),
            ),
            if (_step == 2)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 59,
                  child: ElevatedButton(
                    onPressed: _selectedGoals.isNotEmpty ? _next : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SvibeColors.pink,
                      foregroundColor: SvibeColors.white,
                      disabledBackgroundColor: SvibeColors.textSecondary.withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                    ),
                    child: Text('Continue', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(List<Map<String, String>> items, String? selected, Function(String) onTap) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: items.map((item) {
        final isSelected = selected == item['key'];
        return GestureDetector(
          onTap: () {
            onTap(item['key']!);
            Future.delayed(const Duration(milliseconds: 300), _next);
          },
          child: _optionCard(item['title']!, item['sub']!, isSelected, Icons.style),
        );
      }).toList(),
    );
  }

  Widget _buildMultiSelect(List<Map<String, String>> items) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: items.map((item) {
        final isSelected = _selectedGoals.contains(item['key']);
        return GestureDetector(
          onTap: () => setState(() {
            if (isSelected) {
              _selectedGoals.remove(item['key']);
            } else {
              _selectedGoals.add(item['key']!);
            }
          }),
          child: _optionCard(item['title']!, item['sub']!, isSelected, Icons.star_outline),
        );
      }).toList(),
    );
  }

  Widget _optionCard(String title, String sub, bool isSelected, IconData icon) {
    return Container(
      width: (MediaQuery.of(context).size.width - 60) / 2,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isSelected ? SvibeColors.pinkLight : SvibeColors.white,
        border: Border.all(color: isSelected ? SvibeColors.pink : SvibeColors.border, width: isSelected ? 2 : 1),
        borderRadius: BorderRadius.circular(SvibeRadius.card),
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                height: 80,
                decoration: BoxDecoration(color: SvibeColors.productBg, borderRadius: BorderRadius.circular(SvibeRadius.image)),
                child: Icon(icon, color: SvibeColors.textSecondary, size: 32),
              ),
              const SizedBox(height: 8),
              Text(title, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12, fontWeight: FontWeight.w600)),
              Text(sub, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10)),
            ],
          ),
          if (isSelected)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(color: SvibeColors.pink, shape: BoxShape.circle),
                child: const Icon(Icons.check, color: SvibeColors.white, size: 16),
              ),
            ),
        ],
      ),
    );
  }
}
