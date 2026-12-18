import 'clothing_item.dart';

class Outfit {
  final String id;
  final Map<String, ClothingItem> items;
  final double baseScore;
  final double prefScore;
  final double contextScore;
  final double finalScore;
  final List<String> notes;

  Outfit({
    required this.id,
    required this.items,
    this.baseScore = 0,
    this.prefScore = 0,
    this.contextScore = 0,
    this.finalScore = 0,
    this.notes = const [],
  });

  int get pieceCount => items.length;

  List<ClothingItem> get itemList => items.values.toList();

  Map<String, dynamic> toMap() {
    return {
      'items': items.map((slot, item) => MapEntry(slot, item.id)),
      'baseScore': baseScore,
      'prefScore': prefScore,
      'contextScore': contextScore,
      'finalScore': finalScore,
      'notes': notes,
      'createdAt': DateTime.now().toIso8601String(),
    };
  }
}
