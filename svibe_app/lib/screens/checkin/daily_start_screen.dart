import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../providers/wardrobe_provider.dart';
import '../../widgets/pink_blob.dart';

class DailyStartScreen extends ConsumerWidget {
  const DailyStartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    final service = ref.watch(firestoreServiceProvider);
    final now = DateTime.now();
    final isWeekday = now.weekday <= 5;

    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: PinkBlobPainter())),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Row(
                    children: [
                      Text('S V I B E',
                          style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 4)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: SvibeColors.pink, borderRadius: BorderRadius.circular(20)),
                        child: Text('Bangkok', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 11, fontWeight: FontWeight.w500)),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 32),
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                  decoration: BoxDecoration(
                    color: SvibeColors.ink.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(SvibeRadius.card),
                  ),
                  child: Column(
                    children: [
                      Text('TODAY IS', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 11, letterSpacing: 2)),
                      const SizedBox(height: 4),
                      Text(isWeekday ? 'WEEKDAY' : 'WEEKEND',
                          style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 36, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(
                        isWeekday ? 'Polished, practical, built for your schedule.' : 'Relaxed, expressive, your style your rules.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // Today's events from Firestore
                Expanded(
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: service.watchEvents(user.uid, now),
                    builder: (context, snap) {
                      final events = snap.data ?? [];
                      if (events.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Center(
                            child: Text('No events today\nAdd events in Plan tab',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        itemCount: events.length,
                        itemBuilder: (context, i) {
                          final e = events[i];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: SvibeColors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(SvibeRadius.image),
                            ),
                            child: Row(
                              children: [
                                Text(e['time'] as String? ?? '', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                                const SizedBox(width: 12),
                                Expanded(child: Text(e['title'] as String? ?? '', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 13))),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: SvibeColors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                  child: Text(e['occasion'] as String? ?? '', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 10)),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 8),
                  child: SizedBox(
                    width: double.infinity,
                    height: 59,
                    child: ElevatedButton(
                      onPressed: () => context.push('/checkin'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: SvibeColors.pink,
                        foregroundColor: SvibeColors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                      ),
                      child: Text('Style my look', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 59,
                    child: OutlinedButton(
                      onPressed: () => context.push('/checkin'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SvibeColors.white,
                        side: const BorderSide(color: SvibeColors.white),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                      ),
                      child: Text('Do a check-in instead', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
