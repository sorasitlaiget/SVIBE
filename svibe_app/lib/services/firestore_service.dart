import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/clothing_item.dart';
import '../models/user_profile.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // --- User Profile ---

  Future<void> saveProfile(UserProfile profile) async {
    await _db.collection('users').doc(profile.uid).set(
          profile.toMap(),
          SetOptions(merge: true),
        );
  }

  Future<UserProfile?> getProfile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return UserProfile.fromMap(doc.data()!);
  }

  Stream<UserProfile?> watchProfile(String uid) {
    return _db.collection('users').doc(uid).snapshots().map(
          (doc) => doc.exists ? UserProfile.fromMap(doc.data()!) : null,
        );
  }

  // --- Wardrobe ---

  CollectionReference<Map<String, dynamic>> _wardrobeRef(String uid) =>
      _db.collection('users').doc(uid).collection('wardrobe');

  Future<String> addClothingItem(String uid, ClothingItem item) async {
    final doc = await _wardrobeRef(uid).add(item.toMap());
    return doc.id;
  }

  Future<void> updateClothingItem(
      String uid, String itemId, Map<String, dynamic> data) async {
    await _wardrobeRef(uid).doc(itemId).update(data);
  }

  Future<void> deleteClothingItem(String uid, String itemId) async {
    await _wardrobeRef(uid).doc(itemId).delete();
  }

  Stream<List<ClothingItem>> watchWardrobe(String uid) {
    return _wardrobeRef(uid).orderBy('createdAt', descending: true).snapshots().map(
          (snap) => snap.docs
              .map((doc) => ClothingItem.fromMap(doc.data(), doc.id))
              .toList(),
        );
  }

  Future<List<ClothingItem>> getWardrobe(String uid) async {
    final snap =
        await _wardrobeRef(uid).orderBy('createdAt', descending: true).get();
    return snap.docs
        .map((doc) => ClothingItem.fromMap(doc.data(), doc.id))
        .toList();
  }

  // --- Feedback ---

  Future<void> saveFeedback(
      String uid, String outfitId, String action) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('feedback')
        .add({
      'outfitId': outfitId,
      'action': action,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  // --- Outfits ---

  Future<void> saveOutfit(
      String uid, String outfitId, Map<String, dynamic> data) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('outfits')
        .doc(outfitId)
        .set(data);
  }

  // --- Events (Plan / Daily Start) ---

  CollectionReference<Map<String, dynamic>> _eventsRef(String uid) =>
      _db.collection('users').doc(uid).collection('events');

  Future<String> addEvent(String uid, Map<String, dynamic> event) async {
    final doc = await _eventsRef(uid).add({
      ...event,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Future<void> deleteEvent(String uid, String eventId) async {
    await _eventsRef(uid).doc(eventId).delete();
  }

  Stream<List<Map<String, dynamic>>> watchEvents(String uid, DateTime date) {
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    return _eventsRef(uid)
        .where('date', isGreaterThanOrEqualTo: start.toIso8601String())
        .where('date', isLessThan: end.toIso8601String())
        .orderBy('date')
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              data['id'] = d.id;
              return data;
            }).toList());
  }

  Stream<List<Map<String, dynamic>>> watchAllEvents(String uid) {
    return _eventsRef(uid)
        .orderBy('date')
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              data['id'] = d.id;
              return data;
            }).toList());
  }
}
