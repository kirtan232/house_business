import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/listing_card.dart';
import '../../core/widgets/save_button.dart';
import 'browse_feed.dart';

// Screen 4. Feed of published listings, newest first. Loads more as you scroll.
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  // Start loading the next page a bit before the bottom, so it's usually ready in time.
  void _onScroll() {
    if (_scroll.position.extentAfter < 800) {
      ref.read(browseFeedProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(browseFeedProvider);
    final notifier = ref.read(browseFeedProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Homes for sale'),
        actions: [
          IconButton(
            tooltip: 'Search and filters',
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/browse/search'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: notifier.refresh,
        child: _body(feed, notifier),
      ),
    );
  }

  Widget _body(FeedState feed, BrowseFeed notifier) {
    if (feed.loading && feed.listings.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (feed.listings.isEmpty) {
      // A ListView, so pull to refresh still works on an empty screen.
      return ListView(
        children: [
          const SizedBox(height: 120),
          Icon(Icons.home_work_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(
            feed.error ?? 'No homes for sale yet. Pull down to check again.',
            textAlign: TextAlign.center,
          ),
          if (feed.error != null)
            Center(
              child: TextButton(onPressed: notifier.retry, child: const Text('Try again')),
            ),
        ],
      );
    }

    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: feed.listings.length + 1, // the last row is the footer
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        if (i < feed.listings.length) {
          final listing = feed.listings[i];
          return ListingCard(
            listing: listing,
            onTap: () => context.push('/listing/${listing.id}'),
            trailing: SaveButton(listingId: listing.id!),
          );
        }
        return _Footer(feed: feed, onRetry: notifier.retry, onLoadMore: notifier.loadMore);
      },
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.feed, required this.onRetry, required this.onLoadMore});

  final FeedState feed;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (feed.loadingMore) {
      child = const CircularProgressIndicator();
    } else if (feed.error != null) {
      child = Column(
        children: [
          Text(feed.error!, textAlign: TextAlign.center),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      );
    } else if (feed.hasMore) {
      // Normally scrolling loads more, this is for when the list is too short to scroll.
      child = TextButton(onPressed: onLoadMore, child: const Text('Load more'));
    } else {
      child = Text("That's all ${feed.listings.length} homes for sale.",
          style: Theme.of(context).textTheme.bodySmall);
    }
    return Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: child));
  }
}
