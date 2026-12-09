import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/listing.dart';
import '../models/search_filters.dart';

// Thrown with a message that is ok to show on screen.
class ListingFailure implements Exception {
  const ListingFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

// One page of the browse feed. Pass cursor back in to get the next page.
class FeedPage {
  const FeedPage(this.listings, this.cursor, {required this.hasMore});
  final List<Listing> listings;
  final Object? cursor; // where the next page starts, the screen doesn't look inside it
  final bool hasMore;
}

abstract class ListingRepository {
  // Published listings, newest first, a page at a time.
  Future<FeedPage> fetchFeed({Object? after, int limit = 10});

  // Published listings that match the filters, cheapest first.
  Future<List<Listing>> search(SearchFilters filters);

  // A new ID before saving, so photos can be uploaded to the right folder first.
  String newListingId();

  Future<Listing?> getListing(String id);

  // Live copy of one listing. Emits null if it doesn't exist or you can't see it (someone else's draft).
  Stream<Listing?> watchListing(String id);

  // Every listing this seller made, newest change first.
  Stream<List<Listing>> watchMyListings(String sellerId);

  // Both return true when the server saved it, false when there is no internet and
  // Firestore kept it on the phone to send later.
  Future<bool> createListing(Listing listing);
  Future<bool> updateListing(Listing listing);
}

final listingRepositoryProvider = Provider<ListingRepository>(
  (ref) => FirebaseListingRepository(FirebaseFirestore.instance),
);

class FirebaseListingRepository implements ListingRepository {
  FirebaseListingRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _listings => _db.collection('listings');

  // How long to wait for the server before saying it will upload later.
  static const _serverWait = Duration(seconds: 10);

  @override
  String newListingId() => _listings.doc().id;

  @override
  Future<Listing?> getListing(String id) async {
    try {
      final snap = await _listings.doc(id).get();
      return Listing.fromMap(snap.id, snap.data());
    } on FirebaseException catch (e) {
      debugPrint('[listings] read $id failed: ${e.code}');
      // The rules hide drafts from everyone but the owner, and a missing listing looks the same.
      if (e.code == 'permission-denied') return null;
      throw ListingFailure(_friendly(e));
    }
  }

  @override
  Stream<Listing?> watchListing(String id) {
    final controller = StreamController<Listing?>();
    final sub = _listings.doc(id).snapshots().listen(
      (snap) => controller.add(Listing.fromMap(snap.id, snap.data())),
      onError: (Object e) {
        // The rules hide drafts and archived homes from buyers. Show that as "not found".
        if (e is FirebaseException && e.code == 'permission-denied') {
          controller.add(null);
        } else {
          controller.addError(const ListingFailure("Can't load this home. Check your internet connection."));
        }
      },
    );
    controller.onCancel = sub.cancel;
    return controller.stream;
  }

  @override
  Future<FeedPage> fetchFeed({Object? after, int limit = 10}) async {
    // Uses the (status, createdAt desc) index. The rules need the status filter,
    // because buyers are only allowed to read published listings.
    var query = _listings
        .where('status', isEqualTo: 'published')
        .orderBy('createdAt', descending: true)
        .limit(limit);
    if (after is DocumentSnapshot) query = query.startAfterDocument(after);
    try {
      final snap = await query.get();
      return FeedPage(
        snap.docs.map((d) => Listing.fromMap(d.id, d.data())).nonNulls.toList(),
        snap.docs.isEmpty ? after : snap.docs.last,
        hasMore: snap.docs.length == limit,
      );
    } on FirebaseException catch (e) {
      debugPrint('[listings] feed failed: ${e.code}');
      throw ListingFailure(e.code == 'unavailable'
          ? "Can't reach the server. Check your internet connection."
          : 'Could not load homes (${e.code}). Pull down to try again.');
    }
  }

  @override
  Future<List<Listing>> search(SearchFilters filters) async {
    // Firestore does the city and price part. ZIP, beds, and type are checked in the app.
    Query<Map<String, dynamic>> query = _listings.where('status', isEqualTo: 'published');
    if (filters.city != null) query = query.where('city', isEqualTo: cityCase(filters.city!));
    if (filters.minPrice != null) query = query.where('price', isGreaterThanOrEqualTo: filters.minPrice);
    if (filters.maxPrice != null) query = query.where('price', isLessThanOrEqualTo: filters.maxPrice);
    try {
      final snap = await query.orderBy('price').limit(200).get();
      return snap.docs
          .map((d) => Listing.fromMap(d.id, d.data()))
          .nonNulls
          .where(filters.matches)
          .toList();
    } on FirebaseException catch (e) {
      debugPrint('[listings] search failed: ${e.code}');
      throw const ListingFailure("Search didn't work. Check your internet connection and try again.");
    }
  }

  @override
  Stream<List<Listing>> watchMyListings(String sellerId) {
    // Uses the (sellerId, updatedAt desc) index.
    return _listings
        .where('sellerId', isEqualTo: sellerId)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => Listing.fromMap(d.id, d.data())).nonNulls.toList());
  }

  @override
  Future<bool> createListing(Listing listing) {
    final id = listing.id ?? newListingId();
    return _write(_listings.doc(id).set({
      ...listing.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }));
  }

  @override
  Future<bool> updateListing(Listing listing) {
    // createdAt is left alone. The rules check it doesn't change.
    return _write(_listings.doc(listing.id).update({
      ...listing.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    }));
  }

  Future<bool> _write(Future<void> write) async {
    try {
      await write.timeout(_serverWait);
      return true;
    } on TimeoutException {
      return false; // still queued, Firestore sends it when the internet is back
    } on FirebaseException catch (e) {
      debugPrint('[listings] write failed: ${e.code} ${e.message}');
      throw ListingFailure(_friendly(e));
    }
  }

  String _friendly(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return "You can't save this listing. Only the seller who made it can change it.";
      case 'unavailable':
        return "Can't reach the server. Check your internet connection.";
      default:
        return 'Could not save the listing (${e.code}). Please try again.';
    }
  }
}
