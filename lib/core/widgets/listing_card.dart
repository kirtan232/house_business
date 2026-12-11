import 'package:flutter/material.dart';

import '../../models/listing.dart';
import '../format.dart';
import 'listing_image.dart';

// The photo card used in Browse, Search, and Saved.
class ListingCard extends StatelessWidget {
  const ListingCard({super.key, required this.listing, required this.onTap, this.trailing});

  final Listing listing;
  final VoidCallback onTap;
  final Widget? trailing; // the save heart, or a checkbox on the Saved tab

  // Listed in the last 7 days.
  bool get _isNew {
    final created = listing.createdAt;
    return created != null && DateTime.now().difference(created).inDays < 7;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final place = [if (listing.address != null) listing.address, listing.city, listing.zip].join(', ');

    return Semantics(
      button: true,
      label: '${formatPrice(listing.price)}, ${formatHomeFacts(listing)}, $place',
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ListingImage(listing.photos.isEmpty ? null : listing.photos.first, cacheWidth: 900),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Row(
                        children: [
                          _Badge(listing.type.label),
                          if (_isNew) ...[const SizedBox(width: 6), const _Badge('New', strong: true)],
                        ],
                      ),
                    ),
                    if (listing.photos.length > 1)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: _Badge('${listing.photos.length} photos'),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatPrice(listing.price),
                              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 2),
                          Text(formatHomeFacts(listing), style: theme.textTheme.bodyMedium),
                          const SizedBox(height: 2),
                          Text(place,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.strong = false});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: strong ? colors.primary : Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(color: strong ? colors.onPrimary : Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
