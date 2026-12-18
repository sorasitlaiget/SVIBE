import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';

class AddFirstPiecesScreen extends StatelessWidget {
  const AddFirstPiecesScreen({super.key});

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
                  GestureDetector(
                    onTap: () => context.go('/home'),
                    child: Text('Skip for now', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
                  ),
                ],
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
                  child: Text('YOUR CLOSET',
                      style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Add your first\npieces',
                    style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 26, fontWeight: FontWeight.w700, height: 1.2)),
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: SvibeColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(SvibeRadius.sheet)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Photograph a few things you already own. Svibe removes the background and finds the colors for you.',
                          style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13, height: 1.5)),
                      const SizedBox(height: 24),
                      _step('1', 'Snap or upload', 'A plain background works best'),
                      _step('2', 'We cut it out', 'Background removed automatically'),
                      _step('3', 'We read the colors', 'No tagging or typing'),
                      const Spacer(),
                      Row(
                        children: [
                          Text('Start with 5 pieces',
                              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12)),
                          const Spacer(),
                          Text('0 / 5',
                              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 59,
                        child: ElevatedButton.icon(
                          onPressed: () => context.push('/camera'),
                          icon: const Icon(Icons.camera_alt, size: 20),
                          label: Text('Take a photo', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: SvibeColors.ink,
                            foregroundColor: SvibeColors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 59,
                        child: OutlinedButton(
                          onPressed: () => context.push('/camera'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: SvibeColors.ink,
                            side: const BorderSide(color: SvibeColors.border),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                          ),
                          child: Text('Upload from gallery', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _step(String num, String title, String sub) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              border: Border.all(color: SvibeColors.border),
              shape: BoxShape.circle,
            ),
            child: Center(child: Text(num, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12, fontWeight: FontWeight.w600))),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14, fontWeight: FontWeight.w600)),
              Text(sub, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}
