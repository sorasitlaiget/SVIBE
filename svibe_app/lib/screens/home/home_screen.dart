import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme.dart';
import '../../services/api_service.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _occasion = 'casual';
  final String _weather = 'auto';
  List<Map<String, dynamic>> _outfits = [];
  bool _loading = false;
  String? _error;

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Future<void> _getRecommendations() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = ApiService();
      final result = await api.getRecommendations(
        userId: user.uid,
        weather: _weather,
        occasion: _occasion,
        topK: 5,
      );
      final outfits = (result['outfits'] as List)
          .map((e) => e as Map<String, dynamic>)
          .toList();
      setState(() => _outfits = outfits);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: SvibeColors.textSecondary,
                    child: Text(
                      (user?.displayName ?? 'U')[0].toUpperCase(),
                      style: GoogleFonts.poppins(
                        color: SvibeColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('S V I B E',
                          style: GoogleFonts.poppins(
                            color: SvibeColors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 4,
                          )),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: SvibeColors.pink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Bangkok',
                      style: GoogleFonts.poppins(
                        color: SvibeColors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Good morning + occasion selector
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                _greeting(),
                style: GoogleFonts.poppins(
                  color: SvibeColors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Svibe has styled your day.',
                style: GoogleFonts.poppins(
                  color: SvibeColors.textSecondary,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Occasion chips
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  for (final occ in ['casual', 'work', 'date_night', 'formal_event', 'sport'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _occasionChip(occ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Style my look button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _loading ? null : _getRecommendations,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: SvibeColors.ink,
                    foregroundColor: SvibeColors.white,
                    side: const BorderSide(color: SvibeColors.pink, width: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(SvibeRadius.button),
                    ),
                  ),
                  child: _loading
                      ? const SizedBox(
                          width: 22, height: 22,
                          child: CircularProgressIndicator(
                            color: SvibeColors.pink, strokeWidth: 2))
                      : Text('Style my look',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          )),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Results
            Expanded(
              child: _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off,
                                color: SvibeColors.textSecondary, size: 48),
                            const SizedBox(height: 12),
                            Text('Cannot reach backend',
                                style: GoogleFonts.poppins(
                                    color: SvibeColors.white, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text('Make sure the server is running on port 8000',
                                style: GoogleFonts.poppins(
                                    color: SvibeColors.textSecondary,
                                    fontSize: 12),
                                textAlign: TextAlign.center),
                          ],
                        ),
                      ))
                  : _outfits.isEmpty
                      ? Center(
                          child: Text(
                            'Tap "Style my look" to get recommendations',
                            style: GoogleFonts.poppins(
                                color: SvibeColors.textSecondary, fontSize: 14),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: _outfits.length,
                          itemBuilder: (context, index) =>
                              _outfitCard(index, _outfits[index]),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _occasionChip(String occasion) {
    final selected = _occasion == occasion;
    final label = occasion.replaceAll('_', ' ');
    return GestureDetector(
      onTap: () => setState(() => _occasion = occasion),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? SvibeColors.ink : Colors.transparent,
          border: Border.all(
            color: selected ? SvibeColors.pink : SvibeColors.textSecondary,
            width: selected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label[0].toUpperCase() + label.substring(1),
          style: GoogleFonts.poppins(
            color: selected ? SvibeColors.pink : SvibeColors.textSecondary,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _outfitCard(int index, Map<String, dynamic> outfit) {
    final slots = outfit['slots'] as Map<String, dynamic>? ?? {};
    final scores = outfit['scores'] as Map<String, dynamic>? ?? {};
    final notes = (outfit['notes'] as List?)?.whereType<String>().toList() ?? [];
    final numPieces = outfit['num_pieces'] ?? slots.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SvibeColors.white,
        borderRadius: BorderRadius.circular(SvibeRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Look ${index + 1}',
                style: GoogleFonts.poppins(
                  color: SvibeColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              Text(
                '$numPieces pieces',
                style: GoogleFonts.poppins(
                  color: SvibeColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Slot items
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: slots.entries.map((e) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: SvibeColors.chipGrey,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${e.key}: ${e.value}',
                  style: GoogleFonts.poppins(
                    color: SvibeColors.ink,
                    fontSize: 11,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // Scores
          Row(
            children: [
              _scoreLabel('Base', scores['base']),
              _scoreLabel('Pref', scores['preference']),
              _scoreLabel('Context', scores['context']),
              _scoreLabel('Final', scores['final'], highlight: true),
            ],
          ),

          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              notes.join(' | '),
              style: GoogleFonts.poppins(
                color: SvibeColors.textSecondary,
                fontSize: 10,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _scoreLabel(String label, dynamic value, {bool highlight = false}) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              color: SvibeColors.textSecondary,
              fontSize: 10,
            ),
          ),
          Text(
            value != null ? value.toString() : '—',
            style: GoogleFonts.poppins(
              color: highlight ? SvibeColors.pink : SvibeColors.ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
