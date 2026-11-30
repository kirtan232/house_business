import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/viewing_slot.dart';
import 'listing_repository.dart';

abstract class SlotRepository {
  // Upcoming slots, soonest first.
  Stream<List<ViewingSlot>> watchUpcoming(String listingId);
  Future<void> addSlot(String listingId, DateTime start, DateTime end);
  Future<void> deleteSlot(String listingId, String slotId);
}

final slotRepositoryProvider = Provider<SlotRepository>(
  (ref) => FirebaseSlotRepository(FirebaseFirestore.instance),
);

class FirebaseSlotRepository implements SlotRepository {
  FirebaseSlotRepository(this._db);
  final FirebaseFirestore _db;

  static const _serverWait = Duration(seconds: 10);

  CollectionReference<Map<String, dynamic>> _slots(String listingId) =>
      _db.collection('listings').doc(listingId).collection('slots');

  @override
  Stream<List<ViewingSlot>> watchUpcoming(String listingId) {
    return _slots(listingId)
        .where('start', isGreaterThanOrEqualTo: Timestamp.now())
        .orderBy('start')
        .snapshots()
        .map((snap) => snap.docs.map((d) => ViewingSlot.fromMap(d.id, d.data())).nonNulls.toList());
  }

  @override
  Future<void> addSlot(String listingId, DateTime start, DateTime end) async {
    try {
      // The rules only allow open slots that start in the future.
      await _slots(listingId).add({
        'start': Timestamp.fromDate(start),
        'end': Timestamp.fromDate(end),
        'status': 'open',
      }).timeout(_serverWait);
    } on TimeoutException {
      // No internet. It's already on the list from the phone's cache and uploads later.
    } on FirebaseException catch (e) {
      debugPrint('[slots] add failed: ${e.code}');
      throw ListingFailure(e.code == 'permission-denied'
          ? "Couldn't add that time. Save the listing first, and pick a time in the future."
          : 'Could not add the time (${e.code}). Please try again.');
    }
  }

  @override
  Future<void> deleteSlot(String listingId, String slotId) async {
    try {
      await _slots(listingId).doc(slotId).delete().timeout(_serverWait);
    } on TimeoutException {
      // Same as above, it gets sent when the internet is back.
    } on FirebaseException catch (e) {
      debugPrint('[slots] delete failed: ${e.code}');
      throw ListingFailure(e.code == 'permission-denied'
          ? "A buyer already booked this time, so it can't be removed. Cancel the viewing instead."
          : 'Could not remove the time (${e.code}). Please try again.');
    }
  }
}
