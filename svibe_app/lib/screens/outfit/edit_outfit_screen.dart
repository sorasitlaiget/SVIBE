import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/constants.dart';

import '../../providers/wardrobe_provider.dart';

class EditOutfitScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? outfit;
  const EditOutfitScreen({super.key, this.outfit});

  @override
  ConsumerState<EditOutfitScreen> createState() => _EditOutfitScreenState();
}

class _EditOutfitScreenState extends ConsumerState<EditOutfitScreen> {
  late Map<String, String> _slots;
  String? _swappingSlot;

  @override
  void initState() {
    super.initState();
    _slots = (widget.outfit?['slots'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v.toString())) ??
        {'tops': '', 'bottoms': '', 'shoes': ''};
  }

  @override
  Widget build(BuildContext context) {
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
                  Text('Edit Outfit', style: GoogleFonts.poppins(color: SvibeColors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  GestureDetector(
                    onTap: _save,
                    child: Text('Save', style: GoogleFonts.poppins(color: SvibeColors.pink, fontSize: 14, fontWeight: FontWeight.w600)),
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
                child: _swappingSlot != null ? _buildSwapPicker() : _buildSlotView(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Outfit slots', style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Tap a slot to swap the piece', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 20),
          ..._slots.entries.map((e) => _slotTile(e.key, e.value)),
          const SizedBox(height: 16),
          _addSlotButton(),
        ],
      ),
    );
  }

  Widget _slotTile(String slot, String itemId) {
    return GestureDetector(
      onTap: () => setState(() => _swappingSlot = slot),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: SvibeColors.white,
          border: Border.all(color: SvibeColors.border),
          borderRadius: BorderRadius.circular(SvibeRadius.card),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: SvibeColors.productBg,
                borderRadius: BorderRadius.circular(SvibeRadius.image),
              ),
              child: const Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(slot, style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(itemId.isEmpty ? 'Tap to add' : itemId,
                      style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 11)),
                ],
              ),
            ),
            const Icon(Icons.swap_horiz, color: SvibeColors.textSecondary, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _addSlotButton() {
    return GestureDetector(
      onTap: () {
        _showCategoryPicker();
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SvibeRadius.card),
          border: Border.all(color: SvibeColors.dashed),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add, color: SvibeColors.textSecondary, size: 20),
            const SizedBox(width: 8),
            Text('Add slot', style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  void _showCategoryPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(SvibeRadius.sheet)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pick a category', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppConstants.categories
                  .where((c) => !_slots.containsKey(c))
                  .map((c) => ActionChip(
                        label: Text(c),
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() => _slots[c] = '');
                        },
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwapPicker() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    final wardrobeAsync = ref.watch(wardrobeStreamProvider(user.uid));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _swappingSlot = null),
                child: const Icon(Icons.arrow_back, color: SvibeColors.ink),
              ),
              const SizedBox(width: 12),
              Text('Swap ${_swappingSlot!}',
                  style: GoogleFonts.poppins(color: SvibeColors.ink, fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: wardrobeAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (items) {
              final filtered = items.where((i) => i.category == _swappingSlot).toList();
              if (filtered.isEmpty) {
                return Center(
                  child: Text('No items in ${_swappingSlot!}',
                      style: GoogleFonts.poppins(color: SvibeColors.textSecondary, fontSize: 13)),
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, i) {
                  final item = filtered[i];
                  return GestureDetector(
                    onTap: () => setState(() {
                      _slots[_swappingSlot!] = item.id;
                      _swappingSlot = null;
                    }),
                    child: Container(
                      decoration: BoxDecoration(
                        color: SvibeColors.productBg,
                        borderRadius: BorderRadius.circular(SvibeRadius.image),
                        border: Border.all(
                          color: _slots[_swappingSlot] == item.id ? SvibeColors.pink : SvibeColors.border,
                          width: _slots[_swappingSlot] == item.id ? 2 : 1,
                        ),
                      ),
                      child: item.imageNobgUrl != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(SvibeRadius.image),
                              child: Image.network(item.imageNobgUrl!, fit: BoxFit.contain),
                            )
                          : const Icon(Icons.checkroom, color: SvibeColors.textSecondary),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final service = ref.read(firestoreServiceProvider);
    await service.saveOutfit(
      user.uid,
      'outfit_${DateTime.now().millisecondsSinceEpoch}',
      {'slots': _slots, 'updatedAt': DateTime.now().toIso8601String()},
    );
    if (mounted) context.pop();
  }
}
