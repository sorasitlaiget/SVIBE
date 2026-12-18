import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/clothing_item.dart';
import '../models/user_profile.dart';
import '../services/firestore_service.dart';

final firestoreServiceProvider = Provider((ref) => FirestoreService());

final wardrobeStreamProvider =
    StreamProvider.family<List<ClothingItem>, String>((ref, uid) {
  final service = ref.watch(firestoreServiceProvider);
  return service.watchWardrobe(uid);
});

final userProfileProvider =
    StreamProvider.family<UserProfile?, String>((ref, uid) {
  final service = ref.watch(firestoreServiceProvider);
  return service.watchProfile(uid);
});
