import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/wardrobe_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  static const _seasonColors = {
    'True Spring': [Color(0xFFFFD700), Color(0xFFFF6B35), Color(0xFF7CB342), Color(0xFF4FC3F7), Color(0xFFFF8A65)],
    'True Summer': [Color(0xFF90CAF9), Color(0xFFCE93D8), Color(0xFFB0BEC5), Color(0xFF80CBC4), Color(0xFFF48FB1)],
    'True Autumn': [SvibeColors.olive, SvibeColors.camel, SvibeColors.rust, SvibeColors.mustard, SvibeColors.terracotta],
    'True Winter': [Color(0xFF1A237E), Color(0xFFB71C1C), Color(0xFFFFFFFF), Color(0xFF4A148C), Color(0xFF006064)],
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    final wardrobeAsync = ref.watch(wardrobeStreamProvider(user.uid));
    final profileAsync = ref.watch(userProfileProvider(user.uid));

    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text('Profile', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 28, fontWeight: FontWeight.w700)),
              const SizedBox(height: 24),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: SvibeColors.white, borderRadius: BorderRadius.circular(SvibeRadius.card)),
                child: profileAsync.when(
                  data: (profile) {
                    final season = profile?.season;
                    final colors = _seasonColors[season] ?? [];
                    return Column(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: SvibeColors.ink,
                          child: Text(
                            (user.displayName ?? user.email ?? 'U')[0].toUpperCase(),
                            style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 24, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(user.displayName ?? 'User',
                            style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        if (season != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: SvibeColors.pinkLight, borderRadius: BorderRadius.circular(12)),
                            child: Text('$season Palette',
                                style: GoogleFonts.poppins(color: SvibeColors.pinkDark, fontSize: 11, fontWeight: FontWeight.w600)),
                          )
                        else
                          GestureDetector(
                            onTap: () => context.push('/personal-color'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                border: Border.all(color: SvibeColors.pink),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text('Find your palette →',
                                  style: GoogleFonts.poppins(color: SvibeColors.pink, fontSize: 11, fontWeight: FontWeight.w600)),
                            ),
                          ),
                        if (colors.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: colors.map((c) => _colorDot(c)).toList(),
                          ),
                        ],
                      ],
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator(color: SvibeColors.pink)),
                  error: (_, _) => Text('Error loading profile', style: GoogleFonts.poppins(color: SvibeColors.textSecondary)),
                ),
              ),
              const SizedBox(height: 16),

              // Wardrobe Insights
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: SvibeColors.white, borderRadius: BorderRadius.circular(SvibeRadius.card)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('WARDROBE INSIGHTS',
                        style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1.5)),
                    const SizedBox(height: 16),
                    wardrobeAsync.when(
                      data: (items) {
                        final cats = <String, int>{};
                        for (final item in items) {
                          cats[item.category] = (cats[item.category] ?? 0) + 1;
                        }
                        return Column(
                          children: [
                            _insightRow('Total pieces', '${items.length}'),
                            _insightRow('Categories', '${cats.length}'),
                            _insightRow('Most items',
                                cats.isNotEmpty
                                    ? '${cats.entries.reduce((a, b) => a.value > b.value ? a : b).key} (${cats.entries.reduce((a, b) => a.value > b.value ? a : b).value})'
                                    : '—'),
                          ],
                        );
                      },
                      loading: () => const CircularProgressIndicator(color: SvibeColors.pink),
                      error: (_, _) => Text('Error loading', style: GoogleFonts.poppins(color: SvibeColors.textSecondary)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: SvibeColors.white, borderRadius: BorderRadius.circular(SvibeRadius.card)),
                child: Column(
                  children: [
                    _settingTile(Icons.wb_sunny_outlined, 'Morning mode', 'Routine'),
                    _settingTile(Icons.calendar_month_outlined, 'Calendar integration', 'Google'),
                    _settingTile(Icons.location_on_outlined, 'Weather location', 'Bangkok'),
                    _settingTile(Icons.notifications_outlined, 'Notifications', 'Manage'),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: () async {
                    final auth = ref.read(authServiceProvider);
                    await auth.signOut();
                    if (context.mounted) context.go('/login');
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: SvibeColors.pink,
                    side: const BorderSide(color: SvibeColors.pink),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                  ),
                  child: Text('Sign out', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colorDot(Color color) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      width: 24,
      height: 24,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  Widget _insightRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
          Text(value, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _settingTile(IconData icon, String title, String trailing) {
    return ListTile(
      leading: Icon(icon, color: SvibeColors.ink, size: 22),
      title: Text(title, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(trailing, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, color: SvibeColors.textSecondary, size: 20),
        ],
      ),
    );
  }
}
