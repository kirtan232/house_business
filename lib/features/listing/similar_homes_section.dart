import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/similar_homes.dart';
import '../../core/widgets/listing_image.dart';
import '../../data/listing_repository.dart';
import '../../models/listing.dart';
import '../../models/search_filters.dart';

// All published homes (up to 200), scored against this one. The scoring runs on the phone.
final similarHomesProvider = FutureProvider.autoDispose.family<List<SimilarHome>, Listing>((ref, listing) async {
  final all = await ref.watch(listingRepositoryProvider).search(const SearchFilters());
  return findSimilar(listing, all);
});

// The 3 most similar homes, and how this price compares to them.
class SimilarHomesSection extends ConsumerWidget {
  const SimilarHomesSection({super.key, required this.listing});

  final Listing listing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final similar = ref.watch(similarHomesProvider(listing));
    final theme = Theme.of(context);

    return similar.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => const Text("Couldn't load similar homes right now."),
      data: (homes) {
        if (homes.isEmpty) return const Text('No similar homes for sale right now.');
        final insight = priceInsight(listing, homes);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (insight != null) ...[
              Text(insight, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
            ],
            SizedBox(
              height: 250,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: homes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) => _SimilarCard(home: homes[i]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SimilarCard extends StatelessWidget {
  const _SimilarCard({required this.home});
  final SimilarHome home;

  @override
  Widget build(BuildContext context) {
    final l = home.listing;
    final theme = Theme.of(context);
    return SizedBox(
      width: 220,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/listing/${l.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: ListingImage(l.photos.isEmpty ? null : l.photos.first, cacheWidth: 500),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(formatPrice(l.price),
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                        ),
                        Text('${home.score}% match',
                            style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary)),
                      ],
                    ),
                    Text(formatHomeFacts(l), style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(home.reasons.take(2).join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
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
