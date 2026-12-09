import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/widgets/centered_message.dart';
import '../../core/widgets/listing_image.dart';
import '../../data/listing_repository.dart';
import '../../models/listing.dart';

final _compareProvider = FutureProvider.autoDispose.family<List<Listing>, String>((ref, ids) async {
  final repo = ref.watch(listingRepositoryProvider);
  final listings = await Future.wait(ids.split(',').map(repo.getListing));
  return listings.nonNulls.toList();
});

// Screen 8. Up to 3 saved homes side by side.
class CompareScreen extends ConsumerWidget {
  const CompareScreen({super.key, required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homes = ref.watch(_compareProvider(ids.join(',')));
    return Scaffold(
      appBar: AppBar(title: const Text('Compare')),
      body: homes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const CenteredMessage("Couldn't load these homes. Check your internet connection."),
        data: (list) => list.length < 2
            ? const CenteredMessage('Pick at least 2 saved homes to compare.')
            : _CompareTable(homes: list),
      ),
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.homes});
  final List<Listing> homes;

  static const _columnWidth = 150.0;
  static const _labelWidth = 110.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    int? perSqft(Listing l) => l.sqft == null ? null : (l.price / l.sqft!).round();

    // label, text for each home, and the number used to find the best one.
    final rows = <(String, String Function(Listing), num? Function(Listing)?, bool)>[
      ('Price', (l) => formatPrice(l.price), (l) => l.price, true),
      ('Price per sq ft', (l) => formatPricePerSqft(l) ?? 'Not listed', perSqft, true),
      ('Sq ft', (l) => l.sqft?.toString() ?? 'Not listed', (l) => l.sqft, false),
      ('Beds', (l) => '${l.beds}', (l) => l.beds, false),
      ('Baths', (l) => formatNumber(l.baths), (l) => l.baths, false),
      ('Lot', (l) => l.lotSize == null ? 'Not listed' : '${formatNumber(l.lotSize!)} acres', (l) => l.lotSize, false),
      ('Year built', (l) => l.yearBuilt?.toString() ?? 'Not listed', null, false),
      ('Type', (l) => l.type.label, null, false),
      ('City', (l) => '${l.city} ${l.zip}', null, false),
    ];

    // Index of the best home for a row, or null if there is a tie or missing data.
    int? bestIndex(num? Function(Listing) number, bool lowWins) {
      final values = homes.map(number).toList();
      if (values.any((v) => v == null)) return null;
      final best = values.reduce((a, b) => (lowWins ? a! < b! : a! > b!) ? a : b);
      return values.where((v) => v == best).length == 1 ? values.indexOf(best) : null;
    }

    Widget cell(String text, {bool highlight = false, bool bold = false, double? width}) => Container(
          width: width ?? _columnWidth,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Text(
            text,
            style: TextStyle(
              fontWeight: highlight || bold ? FontWeight.bold : null,
              color: highlight ? Colors.green.shade700 : null,
            ),
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: _labelWidth),
                for (final home in homes)
                  SizedBox(
                    width: _columnWidth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () => context.push('/listing/${home.id}'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: AspectRatio(
                                aspectRatio: 4 / 3,
                                child: ListingImage(home.photos.isEmpty ? null : home.photos.first, cacheWidth: 400),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(home.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final (label, text, number, lowWins) in rows) ...[
              const Divider(height: 1),
              Row(
                children: [
                  cell(label, bold: true, width: _labelWidth),
                  for (var i = 0; i < homes.length; i++)
                    cell(text(homes[i]), highlight: number != null && bestIndex(number, lowWins) == i),
                ],
              ),
            ],
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text('Green is the best value in that row.', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
