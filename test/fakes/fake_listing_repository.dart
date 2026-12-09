import 'dart:async';

import 'package:house_business/data/geocoder.dart';
import 'package:house_business/data/listing_repository.dart';
import 'package:house_business/data/slot_repository.dart';
import 'package:house_business/models/listing.dart';
import 'package:house_business/models/search_filters.dart';
import 'package:house_business/models/viewing_slot.dart';

const _offlineError = ListingFailure("Can't reach the server. Check your internet connection.");

// In-memory listings used by widget tests so they don't need Firestore.
class FakeListingRepository implements ListingRepository {
  final Map<String, Listing> listings = {};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 1;
  bool offline = false; // pretend the write got queued on the phone
  bool failSave = false;

  List<Listing> _mine(String sellerId) =>
      listings.values.where((l) => l.sellerId == sellerId).toList().reversed.toList();

  int feedCalls = 0;
  int? failFeedOnCall; // this call number (1 = first page) throws once

  // Published homes in the order the test added them (treated as newest first).
  // The cursor is just how many have been handed out.
  @override
  Future<FeedPage> fetchFeed({Object? after, int limit = 10}) async {
    feedCalls++;
    if (failFeedOnCall == feedCalls) {
      failFeedOnCall = null;
      throw _offlineError;
    }
    final published = listings.values.where((l) => l.isPublished).toList();
    final start = after as int? ?? 0;
    final page = published.skip(start).take(limit).toList();
    return FeedPage(page, start + page.length, hasMore: start + page.length < published.length);
  }

  bool failSearch = false;

  @override
  Future<List<Listing>> search(SearchFilters filters) async {
    if (failSearch) throw const ListingFailure("Search didn't work. Check your internet connection and try again.");
    return listings.values.where((l) => l.isPublished && filters.matches(l)).toList()
      ..sort((a, b) => a.price.compareTo(b.price));
  }

  @override
  String newListingId() => 'new${_nextId++}';

  @override
  Future<Listing?> getListing(String id) async => listings[id];

  // Like the rules: other people's drafts, sold, and archived homes come back as null.
  String? viewerId;

  Listing? _visible(String id) {
    final l = listings[id];
    if (l == null) return null;
    return l.isPublished || l.sellerId == viewerId ? l : null;
  }

  @override
  Stream<Listing?> watchListing(String id) async* {
    yield _visible(id);
    yield* _changes.stream.map((_) => _visible(id));
  }

  @override
  Stream<List<Listing>> watchMyListings(String sellerId) async* {
    yield _mine(sellerId);
    yield* _changes.stream.map((_) => _mine(sellerId));
  }

  Future<bool> _save(Listing listing) async {
    if (failSave) throw _offlineError;
    listings[listing.id!] = listing;
    _changes.add(null);
    return !offline;
  }

  @override
  Future<bool> createListing(Listing listing) => _save(listing);

  @override
  Future<bool> updateListing(Listing listing) => _save(listing);
}

// Finds every address unless found is false. Counts lookups so tests can check they're skipped.
class FakeGeocoder implements Geocoder {
  bool found = true;
  final List<String> lookups = [];

  @override
  Future<ListingLocation?> locate(String address) async {
    lookups.add(address);
    return found ? const ListingLocation(lat: 33.75, lng: -84.39, geohash: 'dn5bp0000') : null;
  }
}

class FakeSlotRepository implements SlotRepository {
  final Map<String, List<ViewingSlot>> slots = {};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 1;

  List<ViewingSlot> _sorted(String listingId) =>
      [...?slots[listingId]]..sort((a, b) => a.start.compareTo(b.start));

  @override
  Stream<List<ViewingSlot>> watchUpcoming(String listingId) async* {
    yield _sorted(listingId);
    yield* _changes.stream.map((_) => _sorted(listingId));
  }

  @override
  Future<void> addSlot(String listingId, DateTime start, DateTime end) async {
    (slots[listingId] ??= []).add(ViewingSlot(id: 'slot${_nextId++}', start: start, end: end));
    _changes.add(null);
  }

  @override
  Future<void> deleteSlot(String listingId, String slotId) async {
    final slot = slots[listingId]?.firstWhere((s) => s.id == slotId);
    if (slot?.booked ?? false) {
      throw const ListingFailure("A buyer already booked this time, so it can't be removed. Cancel the viewing instead.");
    }
    slots[listingId]?.remove(slot);
    _changes.add(null);
  }
}
