import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_repository.dart';

// Saved homes are in users/{uid}/saved/{listingId}, so the same home can't be saved twice.
abstract class SavedRepository {
  // Listing IDs, newest saved first.
  Stream<List<String>> watchSavedIds(String uid);
  Future<void> save(String uid, String listingId);
  Future<void> unsave(String uid, String listingId);
}

final savedRepositoryProvider = Provider<SavedRepository>(
  (ref) => FirebaseSavedRepository(FirebaseFirestore.instance),
);

// The logged in user's saved IDs. Empty when logged out.
final savedIdsProvider = StreamProvider<List<String>>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final saved = ref.watch(savedRepositoryProvider);
  return auth.userChanges().asyncExpand(
        (user) => user == null ? Stream.value(const <String>[]) : saved.watchSavedIds(user.uid),
      );
});

class FirebaseSavedRepository implements SavedRepository {
  FirebaseSavedRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _saved(String uid) =>
      _db.collection('users').doc(uid).collection('saved');

  @override
  Stream<List<String>> watchSavedIds(String uid) => _saved(uid)
      .orderBy('savedAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map((d) => d.id).toList());

  // Not awaited by the screen. Firestore shows the change right away and sends it in the background.
  @override
  Future<void> save(String uid, String listingId) =>
      _saved(uid).doc(listingId).set({'savedAt': FieldValue.serverTimestamp()});

  @override
  Future<void> unsave(String uid, String listingId) => _saved(uid).doc(listingId).delete();
}
