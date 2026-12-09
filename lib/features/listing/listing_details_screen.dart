import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/maps.dart';
import '../../core/widgets/centered_message.dart';
import '../../core/widgets/listing_image.dart';
import '../../core/widgets/listing_map.dart';
import '../../core/widgets/save_button.dart';
import '../../data/auth_repository.dart';
import '../../data/chat_repository.dart';
import '../../data/listing_repository.dart';
import '../../data/user_repository.dart';
import '../../models/listing.dart';
import 'book_viewing_sheet.dart';
import 'photo_viewer_screen.dart';
import 'similar_homes_section.dart';

final listingProvider = StreamProvider.autoDispose.family<Listing?, String>(
  (ref, id) => ref.watch(listingRepositoryProvider).watchListing(id),
);


// Screen 6. Photos, facts, map, and the seller, with Message and Book buttons at the bottom.
// Similar homes and the Save heart get added in later steps.
class ListingDetailsScreen extends ConsumerWidget {
  const ListingDetailsScreen({super.key, required this.listingId});

  final String listingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listing = ref.watch(listingProvider(listingId));

    return listing.when(
      loading: () => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: CenteredMessage(e.toString())),
      data: (l) => l == null
          ? Scaffold(
              appBar: AppBar(),
              body: const CenteredMessage("This home isn't for sale anymore, or the link is wrong."),
            )
          : _Details(listing: l),
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details({required this.listing});

  final Listing listing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final uid = ref.watch(authRepositoryProvider).currentUser?.uid;
    final isMine = listing.sellerId == uid;
    final openUrl = ref.read(openUrlProvider);

    Future<void> openMaps() async {
      final opened = await openUrl(googleMapsUrl(listing));
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("Couldn't open Google Maps on this phone.")));
      }
    }

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 300,
            actions: [if (!isMine) SaveButton(listingId: listing.id!)],
            flexibleSpace: FlexibleSpaceBar(background: _Gallery(photos: listing.photos)),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            sliver: SliverList.list(
              children: [
                if (isMine && !listing.isPublished)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Chip(label: Text('${listing.status.name[0].toUpperCase()}${listing.status.name.substring(1)}'
                        ' - only you can see this')),
                  ),
                Text(formatPrice(listing.price),
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(formatHomeFacts(listing), style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(listing.fullAddress, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 12),
                Text(listing.title, style: theme.textTheme.titleSmall),
                const Divider(height: 32),
                _FactsGrid(listing: listing),
                if (listing.description != null) ...[
                  const Divider(height: 32),
                  _heading(context, 'About this home'),
                  Text(listing.description!, style: theme.textTheme.bodyMedium),
                ],
                if (listing.amenities.isNotEmpty) ...[
                  const Divider(height: 32),
                  _heading(context, 'Amenities'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [for (final a in listing.amenities) Chip(label: Text(a))],
                  ),
                ],
                const Divider(height: 32),
                _heading(context, 'Location'),
                if (listing.location != null) ...[
                  ListingMap(location: listing.location!, onTap: openMaps),
                  const SizedBox(height: 8),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('No map pin for this home. You can still look up the address.',
                        style: theme.textTheme.bodySmall),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: openMaps,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Open in Google Maps'),
                  ),
                ),
                const Divider(height: 32),
                _heading(context, 'Similar homes'),
                SimilarHomesSection(listing: listing),
                const Divider(height: 32),
                _SellerRow(sellerId: listing.sellerId, isMine: isMine),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _BottomButtons(listing: listing, isMine: isMine),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

// Swipe through the photos. Tap to see them full screen.
class _Gallery extends StatefulWidget {
  const _Gallery({required this.photos});
  final List<String> photos;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    if (photos.isEmpty) return const ListingImage(null);
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: photos.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => PhotoViewerScreen(photos: photos, startAt: i),
            )),
            child: Semantics(
              label: 'Photo ${i + 1} of ${photos.length}. Tap to see it full screen.',
              image: true,
              child: ListingImage(photos[i]),
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
            child: Text('${_page + 1} / ${photos.length}', style: const TextStyle(color: Colors.white)),
          ),
        ),
      ],
    );
  }
}

class _FactsGrid extends StatelessWidget {
  const _FactsGrid({required this.listing});
  final Listing listing;

  @override
  Widget build(BuildContext context) {
    final l = listing;
    final facts = <(IconData, String, String)>[
      (Icons.home_outlined, 'Type', l.type.label),
      (Icons.calendar_today_outlined, 'Year built', l.yearBuilt?.toString() ?? 'Not listed'),
      (Icons.square_foot, 'Size', l.sqft == null ? 'Not listed' : formatHomeFacts(l).split(' · ').last),
      (Icons.grass_outlined, 'Lot', l.lotSize == null ? 'Not listed' : '${formatNumber(l.lotSize!)} acres'),
      (Icons.sell_outlined, 'Price per sq ft', formatPricePerSqft(l) ?? 'Not listed'),
      (Icons.schedule, 'On the market', l.createdAt == null ? 'Just now' : formatListed(l.createdAt!)),
    ];
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        runSpacing: 14,
        children: [
          for (final (icon, label, value) in facts)
            SizedBox(
              width: box.maxWidth / 2,
              child: Row(
                children: [
                  Icon(icon, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.textTheme.bodySmall),
                        Text(value, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SellerRow extends ConsumerWidget {
  const _SellerRow({required this.sellerId, required this.isMine});
  final String sellerId;
  final bool isMine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seller = ref.watch(userProfileProvider(sellerId)).value;
    final photo = seller?.photoUrl;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundImage: photo == null ? null : NetworkImage(photo),
        child: photo == null ? const Icon(Icons.person) : null,
      ),
      title: Text(isMine ? 'Listed by you' : 'Listed by ${seller?.name ?? 'the seller'}'),
      subtitle: const Text('Contact info stays private. Use the app chat.'),
    );
  }
}

class _BottomButtons extends ConsumerWidget {
  const _BottomButtons({required this.listing, required this.isMine});
  final Listing listing;
  final bool isMine;

  // Opens the chat for this home, making it the first time.
  Future<void> _message(BuildContext context, WidgetRef ref) async {
    final uid = ref.read(authRepositoryProvider).currentUser?.uid;
    if (uid == null) return;
    try {
      final threadId = await ref.read(chatRepositoryProvider).openThread(listing, uid);
      if (context.mounted) context.push('/chat/$threadId');
    } on ChatFailure catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: isMine
            ? FilledButton.icon(
                onPressed: () => context.push('/listing-form/${listing.id}'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit listing'),
              )
            : Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => _message(context, ref),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Message'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => showModalBottomSheet(
                        context: context,
                        builder: (_) => BookViewingSheet(listing: listing),
                      ),
                      icon: const Icon(Icons.event_available),
                      label: const Text('Book a viewing'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
