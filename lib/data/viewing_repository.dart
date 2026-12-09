import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/viewing.dart';

class ViewingFailure implements Exception {
  const ViewingFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class ViewingRepository {
  // Calls the bookViewing Cloud Function. Returns the new viewing's ID.
  Future<String> book(String listingId, String slotId);
  Stream<List<Viewing>> watchAsBuyer(String uid);
  Stream<List<Viewing>> watchAsSeller(String uid);
  Future<void> setStatus(String viewingId, ViewingStatus status);
}

final viewingRepositoryProvider = Provider<ViewingRepository>(
  (ref) => FirebaseViewingRepository(
    FirebaseFirestore.instance,
    FirebaseFunctions.instanceFor(region: 'us-east1'),
  ),
);

class FirebaseViewingRepository implements ViewingRepository {
  FirebaseViewingRepository(this._db, this._functions);
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  @override
  Future<String> book(String listingId, String slotId) async {
    try {
      final result = await _functions
          .httpsCallable('bookViewing')
          .call<Map<String, dynamic>>({'listingId': listingId, 'slotId': slotId});
      return result.data['viewingId'] as String;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('[viewings] book failed: ${e.code} ${e.message}');
      // The function's messages are written for people, like "Someone just booked that time".
      throw ViewingFailure(e.code == 'unavailable' || e.code == 'internal'
          ? "Couldn't book. Check your internet connection and try again."
          : e.message ?? "Couldn't book that time.");
    }
  }

  Stream<List<Viewing>> _watch(String field, String uid) => _db
      .collection('viewings')
      .where(field, isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map((d) => Viewing.fromMap(d.id, d.data())).nonNulls.toList());

  @override
  Stream<List<Viewing>> watchAsBuyer(String uid) => _watch('buyerId', uid);

  @override
  Stream<List<Viewing>> watchAsSeller(String uid) => _watch('sellerId', uid);

  // The rules only let the right person make each change (like only the seller confirms).
  @override
  Future<void> setStatus(String viewingId, ViewingStatus status) async {
    try {
      await _db.collection('viewings').doc(viewingId).update({
        'status': status.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      debugPrint('[viewings] status change failed: ${e.code}');
      throw const ViewingFailure("Couldn't update the viewing. Try again.");
    }
  }
}
