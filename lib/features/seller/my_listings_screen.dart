import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/widgets/centered_message.dart';
import '../../data/auth_repository.dart';
import '../../data/listing_repository.dart';
import '../../models/listing.dart';

final myListingsProvider = StreamProvider.autoDispose<List<Listing>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return ref.watch(listingRepositoryProvider).watchMyListings(uid);
});

// The tabs, in order.
const _tabs = [
  (ListingStatus.published, 'Published'),
  (ListingStatus.draft, 'Drafts'),
  (ListingStatus.sold, 'Sold'),
  (ListingStatus.archived, 'Archived'),
];

enum _Action {
  edit('Edit'),
  times('Viewing times'),
  publish('Publish'),
  unpublish('Move to drafts'),
  sold('Mark as sold'),
  relist('Relist'),
  archive('Archive'),
  restore('Restore to drafts');

  const _Action(this.label);
  final String label;
}

// What you can do with a listing depends on where it is now.
List<_Action> _actionsFor(ListingStatus status) => switch (status) {
      ListingStatus.draft => [_Action.edit, _Action.times, _Action.publish, _Action.archive],
      ListingStatus.published => [_Action.edit, _Action.times, _Action.sold, _Action.unpublish, _Action.archive],
      ListingStatus.sold => [_Action.relist, _Action.archive],
      ListingStatus.archived => [_Action.restore],
    };

// Screen 12. The seller's listings split into Published, Drafts, Sold, and Archived.
class MyListingsScreen extends ConsumerWidget {
  const MyListingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listings = ref.watch(myListingsProvider);

    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My listings'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final (status, label) in _tabs)
                Tab(text: '$label (${listings.value?.where((l) => l.status == status).length ?? 0})'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push('/listing-form'),
          icon: const Icon(Icons.add),
          label: const Text('New listing'),
        ),
        body: listings.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => const CenteredMessage("Couldn't load your listings. Check your internet connection."),
          data: (all) {
            if (all.isEmpty) {
              return const CenteredMessage("You haven't listed a home yet. Tap New listing to start.");
            }
            return TabBarView(
              children: [
                for (final (status, label) in _tabs)
                  _ListingList(
                    listings: all.where((l) => l.status == status).toList(),
                    emptyText: 'No ${label.toLowerCase()} listings.',
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ListingList extends StatelessWidget {
  const _ListingList({required this.listings, required this.emptyText});

  final List<Listing> listings;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (listings.isEmpty) return CenteredMessage(emptyText);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), // room for the button
      itemCount: listings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _MyListingCard(listing: listings[i]),
    );
  }
}

class _MyListingCard extends ConsumerWidget {
  const _MyListingCard({required this.listing});

  final Listing listing;

  void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<bool> _confirm(BuildContext context, String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _setStatus(BuildContext context, WidgetRef ref, ListingStatus status, String done) async {
    try {
      final online = await ref.read(listingRepositoryProvider).updateListing(listing.copyWith(status: status));
      if (!context.mounted) return;
      _say(context, online ? done : "$done No internet right now, it will upload when you're back online.");
    } on ListingFailure catch (e) {
      if (context.mounted) _say(context, e.message);
    }
  }

  Future<void> _run(BuildContext context, WidgetRef ref, _Action action) async {
    final id = listing.id!;
    switch (action) {
      case _Action.edit:
        context.push('/listing-form/$id');
      case _Action.times:
        context.push('/viewing-times/$id');
      case _Action.publish || _Action.relist:
        if (listing.photos.isEmpty) {
          _say(context, 'Add at least one photo before publishing.');
          context.push('/listing-form/$id');
          return;
        }
        await _setStatus(context, ref, ListingStatus.published, 'Listing published.');
      case _Action.unpublish:
        await _setStatus(context, ref, ListingStatus.draft, 'Moved to drafts. Buyers no longer see it.');
      case _Action.restore:
        await _setStatus(context, ref, ListingStatus.draft, 'Restored to drafts.');
      case _Action.sold:
        if (await _confirm(context, 'Mark as sold?',
            "Buyers won't see it anymore. You can relist it later.", 'Mark as sold')) {
          if (context.mounted) await _setStatus(context, ref, ListingStatus.sold, 'Marked as sold.');
        }
      case _Action.archive:
        if (await _confirm(context, 'Archive this listing?',
            "It's hidden from buyers. Listings are never deleted, so you can restore it later.", 'Archive')) {
          if (context.mounted) await _setStatus(context, ref, ListingStatus.archived, 'Listing archived.');
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cover = listing.photos.isEmpty ? null : listing.photos.first;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: listing.status == ListingStatus.archived ? null : () => context.push('/listing-form/${listing.id}'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: ColoredBox(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: cover == null
                        ? const Icon(Icons.home_outlined)
                        : Image.network(cover,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(listing.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(formatPrice(listing.price), style: theme.textTheme.titleMedium),
                    Text('${formatHomeFacts(listing)} Â· ${listing.city}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                    if (listing.photos.isEmpty)
                      Text('No photos yet', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
                  ],
                ),
              ),
              PopupMenuButton<_Action>(
                tooltip: 'Listing options',
                onSelected: (a) => _run(context, ref, a),
                itemBuilder: (_) => [
                  for (final a in _actionsFor(listing.status)) PopupMenuItem(value: a, child: Text(a.label)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
