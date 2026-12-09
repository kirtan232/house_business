import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/listing_repository.dart';
import '../../models/listing.dart';

class FeedState {
  const FeedState({
    this.listings = const [],
    this.loading = false,
    this.loadingMore = false,
    this.hasMore = true,
    this.error,
    this.cursor,
  });

  final List<Listing> listings;
  final bool loading; // first page
  final bool loadingMore; // later pages
  final bool hasMore;
  final String? error;
  final Object? cursor;

  FeedState copyWith({
    List<Listing>? listings,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    String? error,
    bool clearError = false,
    Object? cursor,
  }) {
    return FeedState(
      listings: listings ?? this.listings,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: clearError ? null : (error ?? this.error),
      cursor: cursor ?? this.cursor,
    );
  }
}

final browseFeedProvider = NotifierProvider<BrowseFeed, FeedState>(BrowseFeed.new);

// Loads published homes 10 at a time. The screen asks for more when you get near the bottom.
class BrowseFeed extends Notifier<FeedState> {
  static const pageSize = 10;

  @override
  FeedState build() {
    Future.microtask(refresh);
    return const FeedState(loading: true);
  }

  // First page. Also used by pull to refresh.
  Future<void> refresh() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await ref.read(listingRepositoryProvider).fetchFeed(limit: pageSize);
      state = FeedState(listings: page.listings, hasMore: page.hasMore, cursor: page.cursor);
    } on ListingFailure catch (e) {
      // Keep whatever was showing before, and say what went wrong.
      state = state.copyWith(loading: false, error: e.message);
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore || state.error != null) return;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await ref.read(listingRepositoryProvider).fetchFeed(after: state.cursor, limit: pageSize);
      // Skip any home already on screen, in case a new listing moved the pages.
      final shown = state.listings.map((l) => l.id).toSet();
      state = state.copyWith(
        listings: [...state.listings, ...page.listings.where((l) => !shown.contains(l.id))],
        loadingMore: false,
        hasMore: page.hasMore,
        cursor: page.cursor,
      );
    } on ListingFailure catch (e) {
      state = state.copyWith(loadingMore: false, error: e.message);
    }
  }

  // The "Try again" button under the list.
  Future<void> retry() async {
    state = state.copyWith(clearError: true);
    await (state.listings.isEmpty ? refresh() : loadMore());
  }
}
