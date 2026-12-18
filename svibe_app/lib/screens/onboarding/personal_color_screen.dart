import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../models/user_profile.dart';
import '../../providers/wardrobe_provider.dart';
import '../../services/api_service.dart';

class PersonalColorScreen extends ConsumerStatefulWidget {
  const PersonalColorScreen({super.key});

  @override
  ConsumerState<PersonalColorScreen> createState() => _PersonalColorScreenState();
}

class _PersonalColorScreenState extends ConsumerState<PersonalColorScreen> {
  int _phase = 0; // 0=capture, 1=analyzing, 2=result
  Map<String, dynamic>? _result;
  String? _error;

  Future<void> _takeSelfie() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(source: ImageSource.camera, preferredCameraDevice: CameraDevice.front);
    if (img == null) return;
    _startAnalysis(img);
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(source: ImageSource.gallery);
    if (img == null) return;
    _startAnalysis(img);
  }

  Future<void> _startAnalysis(XFile img) async {
    setState(() {
      _phase = 1;
      _error = null;
    });
    try {
      final bytes = await File(img.path).readAsBytes();
      final api = ApiService();
      final result = await api.analyzeColor(bytes);
      if (mounted) {
        setState(() {
          _result = result;
          _phase = 2;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _phase = 0;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Analysis failed. Please try again.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _saveResult() async {
    if (_result == null) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final service = ref.read(firestoreServiceProvider);
    await service.saveProfile(UserProfile(
      uid: user.uid,
      season: _result!['season'] as String,
      seasonConfidence: (_result!['confidence'] as num).toDouble(),
    ));
    if (mounted) context.go('/add-first-pieces');
  }

  List<Color> _parseColors(List<dynamic> hexList) {
    return hexList.map((hex) {
      final h = (hex as String).replaceFirst('#', '');
      return Color(int.parse('FF$h', radix: 16));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: _phase == 0
            ? _buildCapture()
            : _phase == 1
                ? _buildAnalyzing()
                : _buildResult(),
      ),
    );
  }

  Widget _buildCapture() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => context.pop(),
                child: const Icon(Icons.arrow_back, color: SvibeColors.white),
              ),
              const Spacer(),
              Text('Personal Color', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 16, fontWeight: FontWeight.w600)),
              const Spacer(),
              const SizedBox(width: 24),
            ],
          ),
          const Spacer(),
          Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: SvibeColors.pink, width: 3),
              color: SvibeColors.ink.withValues(alpha: 0.5),
            ),
            child: const Icon(Icons.face, color: SvibeColors.textSecondary, size: 80),
          ),
          const SizedBox(height: 32),
          Text('Take a selfie', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('We\'ll analyze your skin tone to find\nyour personal color season.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text('Could not connect to server.\nMake sure the backend is running.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(color: Colors.redAccent, fontSize: 12)),
          ],
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 59,
            child: ElevatedButton(
              onPressed: _takeSelfie,
              style: ElevatedButton.styleFrom(
                backgroundColor: SvibeColors.pink,
                foregroundColor: SvibeColors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.camera_alt, size: 20),
                  const SizedBox(width: 8),
                  Text('Take a selfie', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 59,
            child: OutlinedButton(
              onPressed: _pickFromGallery,
              style: OutlinedButton.styleFrom(
                foregroundColor: SvibeColors.white,
                side: const BorderSide(color: SvibeColors.textSecondary),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
              ),
              child: Text('Upload from gallery', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalyzing() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: CircularProgressIndicator(
              strokeWidth: 4,
              valueColor: AlwaysStoppedAnimation(SvibeColors.pink),
            ),
          ),
          const SizedBox(height: 32),
          Text('Analyzing...', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('Finding your color season',
              style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildResult() {
    final r = _result!;
    final season = r['season'] as String;
    final confidence = ((r['confidence'] as num) * 100).round();
    final colors = _parseColors(r['colors'] as List<dynamic>);
    final description = r['description'] as String;
    final tips = (r['tips'] as List<dynamic>).cast<String>();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              GestureDetector(onTap: () => context.pop(), child: const Icon(Icons.arrow_back, color: SvibeColors.white)),
              const Spacer(),
              Text('Your Result', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 16, fontWeight: FontWeight.w600)),
              const Spacer(),
              const SizedBox(width: 24),
            ],
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: SvibeColors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(SvibeRadius.sheet)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(color: SvibeColors.pinkLight, borderRadius: BorderRadius.circular(20)),
                    child: Text('$confidence% match', style: GoogleFonts.poppins(color: SvibeColors.pinkDark, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 16),
                  Text(season, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 28, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(description,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
                  const SizedBox(height: 24),
                  Text('Your palette', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: colors.map((c) => Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(12), border: Border.all(color: SvibeColors.border)),
                    )).toList(),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: SvibeColors.productBg,
                      borderRadius: BorderRadius.circular(SvibeRadius.card),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Style tips', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        ...tips.map((t) => _tip(t)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 59,
                    child: ElevatedButton(
                      onPressed: _saveResult,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: SvibeColors.pink,
                        foregroundColor: SvibeColors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SvibeRadius.button)),
                      ),
                      child: Text('Save & Continue', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tip(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          const Icon(Icons.check_circle, color: SvibeColors.pink, size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12))),
        ],
      ),
    );
  }
}
