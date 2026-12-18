import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/clothing_item.dart';
import '../../providers/wardrobe_provider.dart';

class ItemDetailScreen extends ConsumerWidget {
  final ClothingItem item;
  const ItemDetailScreen({super.key, required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = item.dominantColors.take(5).toList();

    return Scaffold(
      backgroundColor: SvibeColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  GestureDetector(onTap: () => context.pop(), child: const Icon(Icons.arrow_back, color: SvibeColors.white)),
                  const Spacer(),
                  Text('Item Detail', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _confirmDelete(context, ref),
                    child: const Icon(Icons.delete_outline, color: SvibeColors.textSecondary),
                  ),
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
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 200,
                          height: 240,
                          decoration: BoxDecoration(
                            color: SvibeColors.productBg,
                            borderRadius: BorderRadius.circular(SvibeRadius.card),
                          ),
                          child: (item.imageNobgUrl != null && item.imageNobgUrl!.isNotEmpty)
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(SvibeRadius.card),
                                  child: Image.network(item.imageNobgUrl!, fit: BoxFit.contain),
                                )
                              : item.imageUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(SvibeRadius.card),
                                      child: Image.network(item.imageUrl, fit: BoxFit.contain),
                                    )
                                  : const Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 64),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(item.id, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          _tag(item.category),
                          _tag(item.warmthLabel),
                          _tag(item.formalityLabel),
                          _tag(item.sleeveLabel),
                          if (item.subType != null) _tag(item.subType!),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (colors.isNotEmpty) ...[
                        Text('Dominant colors', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        Row(
                          children: colors.map((rgb) {
                            final r = rgb.isNotEmpty ? rgb[0] : 128;
                            final g = rgb.length > 1 ? rgb[1] : 128;
                            final b = rgb.length > 2 ? rgb[2] : 128;
                            return Container(
                              width: 36,
                              height: 36,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: Color.fromARGB(255, r, g, b),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: SvibeColors.border),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                      ],
                      _infoRow('Category', item.category),
                      _infoRow('Warmth', item.warmthLabel),
                      _infoRow('Formality', item.formalityLabel),
                      _infoRow('Sleeve', item.sleeveLabel),
                      if (item.subType != null) _infoRow('Sub-type', item.subType!),
                      const SizedBox(height: 20),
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
                            Text('Wear stats', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 8),
                            _statRow('Added', item.createdAt.toString().substring(0, 10)),
                          ],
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

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: SvibeColors.chipGrey, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 11)),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(label, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12))),
          Expanded(flex: 3, child: Text(value, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 12)),
          Text(value, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete item?'),
        content: const Text('This will remove the item from your closet.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                final service = ref.read(firestoreServiceProvider);
                await service.deleteClothingItem(user.uid, item.id);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) context.pop();
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
