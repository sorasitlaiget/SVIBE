class ClothingItem {
  final String id;
  final String category;
  final String imageUrl;
  final String? imageNobgUrl;
  final List<List<int>> dominantColors;
  final Map<String, dynamic> attributes;
  final List<double>? embedding;
  final DateTime createdAt;

  ClothingItem({
    required this.id,
    required this.category,
    required this.imageUrl,
    this.imageNobgUrl,
    this.dominantColors = const [],
    this.attributes = const {},
    this.embedding,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  String get warmthLabel =>
      (attributes['warmth'] as Map?)?['label'] as String? ?? 'medium';

  String get formalityLabel =>
      (attributes['formality'] as Map?)?['label'] as String? ?? 'casual';

  String get sleeveLabel =>
      (attributes['sleeve_length'] as Map?)?['label'] as String? ?? 'n/a';

  String? get subType => attributes['sub_type'] as String?;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'category': category,
      'imageUrl': imageUrl,
      'imageNobgUrl': imageNobgUrl,
      'dominantColors': dominantColors,
      'attributes': attributes,
      'embedding': embedding,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory ClothingItem.fromMap(Map<String, dynamic> map, String docId) {
    return ClothingItem(
      id: docId,
      category: map['category'] as String? ?? '',
      imageUrl: map['imageUrl'] as String? ?? '',
      imageNobgUrl: map['imageNobgUrl'] as String?,
      dominantColors: (map['dominantColors'] as List?)
              ?.map((c) => (c as List).map((v) => v as int).toList())
              .toList() ??
          [],
      attributes: map['attributes'] as Map<String, dynamic>? ?? {},
      embedding: (map['embedding'] as List?)
          ?.map((v) => (v as num).toDouble())
          .toList(),
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'] as String)
          : DateTime.now(),
    );
  }
}
