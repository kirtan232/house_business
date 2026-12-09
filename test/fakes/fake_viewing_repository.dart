import 'dart:async';

import 'package:house_business/data/viewing_repository.dart';
import 'package:house_business/models/viewing.dart';

// Viewings in memory. book() just records what was booked, like a call to the Cloud Function.
class FakeViewingRepository implements ViewingRepository {
  final List<Viewing> viewings = [];
  final List<(String, String)> booked = []; // (listingId, slotId)
  String? failBooking; // the message the Cloud Function would send back
  final _changes = StreamController<void>.broadcast();

  Stream<List<Viewing>> _watch(bool Function(Viewing) test) async* {
    yield viewings.where(test).toList();
    yield* _changes.stream.map((_) => viewings.where(test).toList());
  }

  @override
  Future<String> book(String listingId, String slotId) async {
    if (failBooking != null) throw ViewingFailure(failBooking!);
    booked.add((listingId, slotId));
    return 'v${booked.length}';
  }

  @override
  Stream<List<Viewing>> watchAsBuyer(String uid) => _watch((v) => v.buyerId == uid);

  @override
  Stream<List<Viewing>> watchAsSeller(String uid) => _watch((v) => v.sellerId == uid);

  @override
  Future<void> setStatus(String viewingId, ViewingStatus status) async {
    final i = viewings.indexWhere((v) => v.id == viewingId);
    final v = viewings[i];
    viewings[i] = Viewing(
      id: v.id,
      listingId: v.listingId,
      listingTitle: v.listingTitle,
      buyerId: v.buyerId,
      sellerId: v.sellerId,
      start: v.start,
      end: v.end,
      status: status,
    );
    _changes.add(null);
  }
}
