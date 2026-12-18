import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../core/constants.dart';
import '../../models/clothing_item.dart';
import '../../services/api_service.dart';
import '../../providers/wardrobe_provider.dart';

class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key});

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen> {
  final _picker = ImagePicker();

  // States: idle → picked → processing → review → saved
  String _state = 'idle';
  Uint8List? _rawImageBytes;
  Uint8List? _nobgImageBytes;
  String _category = 'tops';
  Map<String, dynamic>? _processedResult;
  bool _saving = false;

  Future<void> _pickImage(ImageSource source) async {
    final file = await _picker.pickImage(source: source, maxWidth: 1024);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    setState(() {
      _rawImageBytes = bytes;
      _state = 'picked';
    });
  }

  Future<void> _processImage() async {
    if (_rawImageBytes == null) return;

    setState(() => _state = 'processing');

    try {
      final api = ApiService();
      final result = await api.processImage(_rawImageBytes!, category: _category);
      final nobgB64 = result['nobg_image_base64'] as String;
      _nobgImageBytes = base64Decode(nobgB64);

      setState(() {
        _processedResult = result;
        _state = 'review';
      });
    } catch (e) {
      setState(() => _state = 'picked');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processing failed: $e')),
        );
      }
    }
  }

  Future<void> _saveToCloset() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _processedResult == null) return;

    setState(() => _saving = true);

    try {
      final attrs = _processedResult!['attributes'] as Map<String, dynamic>;
      final colors = (_processedResult!['colors'] as List?)
          ?.map((c) => (c['rgb'] as List).map((v) => v as int).toList())
          .toList() ?? [];
      final embedding = (_processedResult!['embedding'] as List?)
          ?.map((v) => (v as num).toDouble())
          .toList();

      final ts = DateTime.now().millisecondsSinceEpoch;
      final itemId = 'item_$ts';
      final storage = FirebaseStorage.instance;

      final rawRef = storage.ref('wardrobe/${user.uid}/$itemId/raw.jpg');
      await rawRef.putData(
        _rawImageBytes!,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final rawUrl = await rawRef.getDownloadURL();

      String? nobgUrl;
      if (_nobgImageBytes != null) {
        final nobgRef = storage.ref('wardrobe/${user.uid}/$itemId/nobg.png');
        await nobgRef.putData(
          _nobgImageBytes!,
          SettableMetadata(contentType: 'image/png'),
        );
        nobgUrl = await nobgRef.getDownloadURL();
      }

      final item = ClothingItem(
        id: itemId,
        category: _category,
        imageUrl: rawUrl,
        imageNobgUrl: nobgUrl,
        dominantColors: colors,
        attributes: {
          'warmth': {'label': attrs['warmth'], 'confidence': attrs['warmth_confidence']},
          'formality': {'label': attrs['formality'], 'confidence': attrs['formality_confidence']},
          'sleeve_length': {'label': attrs['sleeve_length']},
          if (attrs['sub_type'] != null) 'sub_type': attrs['sub_type'],
        },
        embedding: embedding,
      );

      final service = ref.read(firestoreServiceProvider);
      await service.addClothingItem(user.uid, item);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Added to closet!')),
        );
        setState(() {
          _state = 'idle';
          _rawImageBytes = null;
          _nobgImageBytes = null;
          _processedResult = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: switch (_state) {
          'idle' => _buildIdle(),
          'picked' => _buildPicked(),
          'processing' => _buildProcessing(),
          'review' => _buildReview(),
          _ => _buildIdle(),
        },
      ),
    );
  }

  Widget _buildIdle() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () => context.pop(),
              child: const Icon(Icons.close, color: SvibeColors.white, size: 24),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: SvibeColors.pink,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('YOUR CLOSET',
                style: GoogleFonts.poppins(
                  color: SvibeColors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                )),
          ),
          const SizedBox(height: 12),
          Text('Add your\nfirst pieces',
              style: GoogleFonts.poppins(
                color: SvibeColors.white,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                height: 1.1,
              )),
          const SizedBox(height: 24),

          // White card with instructions
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: SvibeColors.white,
              borderRadius: BorderRadius.circular(SvibeRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Photograph a few things you already own. Svibe removes the background and finds the colors for you.',
                    style: GoogleFonts.poppins(
                      color: SvibeColors.textSecondary,
                      fontSize: 13,
                    )),
                const SizedBox(height: 20),
                _step('1', 'Snap or upload', 'A plain background works best'),
                const SizedBox(height: 12),
                _step('2', 'We cut it out', 'Background removed automatically'),
                const SizedBox(height: 12),
                _step('3', 'We read the colors', 'No tagging or typing'),
              ],
            ),
          ),

          const Spacer(),

          SizedBox(
            width: double.infinity,
            height: 59,
            child: ElevatedButton(
              onPressed: () => _pickImage(ImageSource.camera),
              style: ElevatedButton.styleFrom(
                backgroundColor: SvibeColors.ink,
                foregroundColor: SvibeColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(SvibeRadius.button),
                ),
              ),
              child: Text('Take a photo',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 59,
            child: OutlinedButton(
              onPressed: () => _pickImage(ImageSource.gallery),
              style: OutlinedButton.styleFrom(
                foregroundColor: SvibeColors.white,
                side: const BorderSide(color: SvibeColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(SvibeRadius.button),
                ),
              ),
              child: Text('Upload from gallery',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _step(String num, String title, String subtitle) {
    return Row(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: SvibeColors.pinkLight,
          child: Text(num,
              style: GoogleFonts.poppins(
                color: SvibeColors.pinkDark,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              )),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                  color: SvibeColors.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                )),
            Text(subtitle,
                style: GoogleFonts.poppins(
                  color: SvibeColors.textSecondary,
                  fontSize: 11,
                )),
          ],
        ),
      ],
    );
  }

  Widget _buildPicked() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: SvibeColors.white),
                onPressed: () => setState(() {
                  _state = 'idle';
                  _rawImageBytes = null;
                }),
              ),
              Text('Add a piece',
                  style: GoogleFonts.poppins(
                    color: SvibeColors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
          const SizedBox(height: 16),

          // Preview
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: SvibeColors.productBg,
                borderRadius: BorderRadius.circular(SvibeRadius.image),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SvibeRadius.image),
                child: Image.memory(_rawImageBytes!, fit: BoxFit.contain),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Category selector
          Text('Category',
              style: GoogleFonts.poppins(
                color: SvibeColors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              )),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: SvibeColors.textSecondary),
              borderRadius: BorderRadius.circular(SvibeRadius.input),
            ),
            child: DropdownButton<String>(
              value: _category,
              isExpanded: true,
              dropdownColor: SvibeColors.ink,
              style: GoogleFonts.poppins(
                  color: SvibeColors.white, fontSize: 14),
              underline: const SizedBox(),
              items: AppConstants.categories.map((c) {
                return DropdownMenuItem(
                  value: c,
                  child: Text(c[0].toUpperCase() + c.substring(1)),
                );
              }).toList(),
              onChanged: (v) => setState(() => _category = v ?? 'tops'),
            ),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 59,
            child: ElevatedButton(
              onPressed: _processImage,
              style: ElevatedButton.styleFrom(
                backgroundColor: SvibeColors.pink,
                foregroundColor: SvibeColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(SvibeRadius.button),
                ),
              ),
              child: Text('Process image',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProcessing() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              color: SvibeColors.pink,
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 24),
          Text('Cutting it out',
              style: GoogleFonts.poppins(
                color: SvibeColors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              )),
          const SizedBox(height: 8),
          Text('Removing the background, reading colors',
              style: GoogleFonts.poppins(
                color: SvibeColors.textSecondary,
                fontSize: 13,
              )),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _processingChip('Cut-out', true),
              const SizedBox(width: 8),
              _processingChip('Type', false),
              const SizedBox(width: 8),
              _processingChip('Colors', false),
            ],
          ),
        ],
      ),
    );
  }

  Widget _processingChip(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: active ? SvibeColors.pinkLight : Colors.transparent,
        border: active
            ? null
            : Border.all(color: SvibeColors.textSecondary),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label,
          style: GoogleFonts.poppins(
            color: active ? SvibeColors.pinkDark : SvibeColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          )),
    );
  }

  Widget _buildReview() {
    final attrs = _processedResult?['attributes'] as Map<String, dynamic>? ?? {};
    final colors = (_processedResult?['colors'] as List?) ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: SvibeColors.white),
                onPressed: () => setState(() {
                  _state = 'picked';
                  _processedResult = null;
                  _nobgImageBytes = null;
                }),
              ),
              Text('NEW PIECE',
                  style: GoogleFonts.poppins(
                    color: SvibeColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                  )),
            ],
          ),
          const SizedBox(height: 8),
          Text('Review your piece',
              style: GoogleFonts.poppins(
                color: SvibeColors.white,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              )),
          const SizedBox(height: 16),

          // Raw vs nobg comparison
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('RAW PHOTO',
                        style: GoogleFonts.poppins(
                          color: SvibeColors.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        )),
                    const SizedBox(height: 6),
                    Container(
                      height: 120,
                      decoration: BoxDecoration(
                        color: SvibeColors.productBg,
                        borderRadius:
                            BorderRadius.circular(SvibeRadius.image),
                      ),
                      child: ClipRRect(
                        borderRadius:
                            BorderRadius.circular(SvibeRadius.image),
                        child: Image.memory(_rawImageBytes!,
                            fit: BoxFit.contain),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    Text('BACKGROUND REMOVED',
                        style: GoogleFonts.poppins(
                          color: SvibeColors.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        )),
                    const SizedBox(height: 6),
                    Container(
                      height: 120,
                      decoration: BoxDecoration(
                        color: SvibeColors.pinkLight,
                        borderRadius:
                            BorderRadius.circular(SvibeRadius.image),
                      ),
                      child: _nobgImageBytes != null
                          ? ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(SvibeRadius.image),
                              child: Image.memory(_nobgImageBytes!,
                                  fit: BoxFit.contain),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Detected details
          Row(
            children: [
              Text('Detected details',
                  style: GoogleFonts.poppins(
                    color: SvibeColors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  )),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(color: SvibeColors.pink),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('Tap to edit',
                    style: GoogleFonts.poppins(
                      color: SvibeColors.pink,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    )),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Attribute chips
          _detailRow('Category', _category),
          _detailRow('Formality', attrs['formality']?.toString() ?? '—'),
          _detailRow('Warmth', attrs['warmth']?.toString() ?? '—'),
          _detailRow('Sleeve', attrs['sleeve_length']?.toString() ?? '—'),
          if (attrs['sub_type'] != null)
            _detailRow('Sub-type', attrs['sub_type'].toString()),
          const SizedBox(height: 16),

          // Dominant colors
          Text('Dominant colors',
              style: GoogleFonts.poppins(
                color: SvibeColors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              )),
          const SizedBox(height: 8),
          Row(
            children: [
              ...colors.take(5).map((c) {
                final rgb = c['rgb'] as List;
                return Container(
                  margin: const EdgeInsets.only(right: 8),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Color.fromRGBO(rgb[0] as int, rgb[1] as int,
                        rgb[2] as int, 1),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: SvibeColors.white.withValues(alpha: 0.3)),
                  ),
                );
              }),
              Text('${colors.length} colors found',
                  style: GoogleFonts.poppins(
                    color: SvibeColors.textSecondary,
                    fontSize: 11,
                  )),
            ],
          ),
          const SizedBox(height: 32),

          // Confirm button
          SizedBox(
            width: double.infinity,
            height: 59,
            child: ElevatedButton(
              onPressed: _saving ? null : _saveToCloset,
              style: ElevatedButton.styleFrom(
                backgroundColor: SvibeColors.ink,
                foregroundColor: SvibeColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(SvibeRadius.button),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(
                        color: SvibeColors.white, strokeWidth: 2))
                  : Text('Confirm & Add to Closet',
                      style: GoogleFonts.poppins(
                          fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(label,
                style: GoogleFonts.poppins(
                  color: SvibeColors.textSecondary,
                  fontSize: 12,
                )),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: SvibeColors.chipGrey.withValues(alpha: 0.15),
              border: Border.all(
                  color: SvibeColors.textSecondary.withValues(alpha: 0.3)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              value[0].toUpperCase() + value.substring(1).replaceAll('_', ' '),
              style: GoogleFonts.poppins(
                color: SvibeColors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
