import 'dart:async';

import 'package:house_business/data/saved_repository.dart';

// Saved homes in memory. Newest saved first, like the real one.
class FakeSavedRepository implements SavedRepository {
  final Map<String, List<String>> saved = {};
  final _changes = StreamController<void>.broadcast();

  List<String> _ids(String uid) => List.of(saved[uid] ?? const []);

  @override
  Stream<List<String>> watchSavedIds(String uid) async* {
    yield _ids(uid);
    yield* _changes.stream.map((_) => _ids(uid));
  }

  @override
  Future<void> save(String uid, String listingId) async {
    (saved[uid] ??= []).insert(0, listingId);
    _changes.add(null);
  }

  @override
  Future<void> unsave(String uid, String listingId) async {
    saved[uid]?.remove(listingId);
    _changes.add(null);
  }
}
