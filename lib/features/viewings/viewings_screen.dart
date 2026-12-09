import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/widgets/centered_message.dart';
import '../../data/auth_repository.dart';
import '../../data/user_repository.dart';
import '../../data/viewing_repository.dart';
import '../../models/viewing.dart';

final buyerViewingsProvider = StreamProvider.autoDispose<List<Viewing>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return ref.watch(viewingRepositoryProvider).watchAsBuyer(uid);
});

final sellerViewingsProvider = StreamProvider.autoDispose<List<Viewing>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return ref.watch(viewingRepositoryProvider).watchAsSeller(uid);
});

// Upcoming first (soonest at the top), then past ones.
List<Viewing> sortViewings(List<Viewing> list) {
  final upcoming = list.where((v) => !v.isPast).toList()..sort((a, b) => a.start.compareTo(b.start));
  final past = list.where((v) => v.isPast).toList()..sort((a, b) => b.start.compareTo(a.start));
  return [...upcoming, ...past];
}

// Screen 11. Sellers confirm or decline requests. Buyers see their viewings and can cancel.
class ViewingsScreen extends ConsumerWidget {
  const ViewingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSeller = ref.watch(currentProfileProvider).value?.isSeller ?? false;
    final mine = ref.watch(buyerViewingsProvider);
    final requests = isSeller ? ref.watch(sellerViewingsProvider) : const AsyncData(<Viewing>[]);

    if (mine.isLoading || requests.isLoading) {
      return Scaffold(appBar: AppBar(title: const Text('Viewings')), body: const Center(child: CircularProgressIndicator()));
    }
    if (mine.hasError || requests.hasError) {
      return Scaffold(
        appBar: AppBar(title: const Text('Viewings')),
        body: const CenteredMessage("Couldn't load viewings. Check your internet connection."),
      );
    }

    final asSeller = sortViewings(requests.value ?? const []);
    final asBuyer = sortViewings(mine.value ?? const []);

    return Scaffold(
      appBar: AppBar(title: const Text('Viewings')),
      body: asSeller.isEmpty && asBuyer.isEmpty
          ? CenteredMessage(isSeller
              ? 'No viewings yet. When a buyer books one of your times it shows up here.'
              : 'No viewings yet. Open a home and tap Book a viewing.')
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (asSeller.isNotEmpty) ...[
                  _heading(context, 'Requests for your homes'),
                  for (final v in asSeller) _ViewingCard(viewing: v, iAmSeller: true),
                ],
                if (asBuyer.isNotEmpty) ...[
                  _heading(context, "Homes you're going to see"),
                  for (final v in asBuyer) _ViewingCard(viewing: v, iAmSeller: false),
                ],
              ],
            ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _ViewingCard extends ConsumerWidget {
  const _ViewingCard({required this.viewing, required this.iAmSeller});

  final Viewing viewing;
  final bool iAmSeller;

  Future<void> _change(BuildContext context, WidgetRef ref, ViewingStatus status) async {
    if (status == ViewingStatus.cancelled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel this viewing?'),
          content: const Text('The time will open up again for other buyers.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancel viewing')),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await ref.read(viewingRepositoryProvider).setStatus(viewing.id, status);
    } on ViewingFailure catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = viewing;
    final other = ref.watch(userProfileProvider(iAmSeller ? v.buyerId : v.sellerId)).value?.name ?? '...';
    final status = v.isPast && v.status != ViewingStatus.cancelled && v.status != ViewingStatus.declined
        ? 'Past'
        : v.status.label;
    final color = switch (v.status) {
      ViewingStatus.confirmed => Colors.green,
      ViewingStatus.requested => Colors.orange,
      _ => Colors.grey,
    };

    // Only the changes the security rules allow.
    final actions = <(String, ViewingStatus)>[
      if (!v.isPast && iAmSeller && v.status == ViewingStatus.requested) ...[
        ('Decline', ViewingStatus.declined),
        ('Confirm', ViewingStatus.confirmed),
      ],
      if (!v.isPast && iAmSeller && v.status == ViewingStatus.confirmed) ('Cancel', ViewingStatus.cancelled),
      if (!v.isPast && !iAmSeller && (v.status == ViewingStatus.requested || v.status == ViewingStatus.confirmed))
        ('Cancel', ViewingStatus.cancelled),
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(v.listingTitle),
              subtitle: Text('${formatSlot(v.start, v.end)}\n${iAmSeller ? 'Buyer' : 'Seller'}: $other'),
              isThreeLine: true,
              trailing: Chip(
                label: Text(status),
                labelStyle: TextStyle(color: color.shade800),
                side: BorderSide(color: color),
              ),
              onTap: () => context.push('/listing/${v.listingId}'),
            ),
            if (actions.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (final (label, newStatus) in actions)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: newStatus == ViewingStatus.confirmed
                          ? FilledButton(
                              // The theme makes filled buttons full width, which can't fit in a Row.
                              style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                              onPressed: () => _change(context, ref, newStatus),
                              child: Text(label),
                            )
                          : OutlinedButton(onPressed: () => _change(context, ref, newStatus), child: Text(label)),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
