import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/clothing_item.dart';
import '../../providers/wardrobe_provider.dart';

class WardrobeScreen extends ConsumerStatefulWidget {
  const WardrobeScreen({super.key});

  @override
  ConsumerState<WardrobeScreen> createState() => _WardrobeScreenState();
}

class _WardrobeScreenState extends ConsumerState<WardrobeScreen> {
  String _selectedCategory = 'All';

  static const _categories = [
    'All', 'tops', 'bottoms', 'outerwear', 'all-body', 'shoes',
    'bags', 'hats', 'jewellery', 'sunglasses', 'scarves',
    'belts', 'watches', 'ties', 'accessories',
  ];

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    final wardrobeAsync = ref.watch(wardrobeStreamProvider(user.uid));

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
                  Text(
                    'My Closet',
                    style: GoogleFonts.poppins(
                      color: SvibeColors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  wardrobeAsync.when(
                    data: (items) => Text(
                      '${items.length} pieces',
                      style: GoogleFonts.poppins(
                        color: SvibeColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Category tabs
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: _categories.map((cat) {
                  final selected = _selectedCategory == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedCategory = cat),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? SvibeColors.white : Colors.transparent,
                          border: selected
                              ? null
                              : Border.all(color: SvibeColors.textSecondary),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          cat == 'All'
                              ? 'All'
                              : cat[0].toUpperCase() + cat.substring(1),
                          style: GoogleFonts.poppins(
                            color: selected
                                ? SvibeColors.ink
                                : SvibeColors.textSecondary,
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            // Grid
            Expanded(
              child: wardrobeAsync.when(
                data: (items) {
                  final filtered = _selectedCategory == 'All'
                      ? items
                      : items
                          .where((i) => i.category == _selectedCategory)
                          .toList();

                  if (filtered.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.checkroom,
                              size: 64,
                              color: SvibeColors.textSecondary
                                  .withValues(alpha: 0.3)),
                          const SizedBox(height: 12),
                          Text(
                            _selectedCategory == 'All'
                                ? 'Your closet is empty'
                                : 'No $_selectedCategory items',
                            style: GoogleFonts.poppins(
                              color: SvibeColors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add pieces with the camera tab',
                            style: GoogleFonts.poppins(
                              color: SvibeColors.textSecondary
                                  .withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.75,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) =>
                        _itemCard(filtered[index]),
                  );
                },
                loading: () => const Center(
                    child:
                        CircularProgressIndicator(color: SvibeColors.pink)),
                error: (e, s) => Center(
                  child: Text('Error: $e',
                      style: GoogleFonts.poppins(
                          color: SvibeColors.textSecondary)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemCard(ClothingItem item) {
    return GestureDetector(
      onTap: () => context.push('/item-detail', extra: item),
      child: Container(
      decoration: BoxDecoration(
        color: SvibeColors.white,
        borderRadius: BorderRadius.circular(SvibeRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: SvibeColors.productBg,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(SvibeRadius.card),
                  topRight: Radius.circular(SvibeRadius.card),
                ),
              ),
              child: _itemImage(item),
            ),
          ),

          // Info
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.id,
                  style: GoogleFonts.poppins(
                    color: SvibeColors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.category} · ${item.formalityLabel}',
                  style: GoogleFonts.poppins(
                    color: SvibeColors.textSecondary,
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _itemImage(ClothingItem item) {
    final radius = const BorderRadius.only(
      topLeft: Radius.circular(SvibeRadius.card),
      topRight: Radius.circular(SvibeRadius.card),
    );
    final url = item.imageNobgUrl ?? (item.imageUrl.isNotEmpty ? item.imageUrl : null);
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.network(url, fit: BoxFit.contain,
          errorBuilder: (_, e, s) => const Center(child: Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 40)),
        ),
      );
    }
    return const Center(child: Icon(Icons.checkroom, color: SvibeColors.textSecondary, size: 40));
  }
}
