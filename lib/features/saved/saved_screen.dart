import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/centered_message.dart';
import '../../core/widgets/listing_card.dart';
import '../../core/widgets/save_button.dart';
import '../../data/auth_repository.dart';
import '../../data/listing_repository.dart';
import '../../data/saved_repository.dart';
import '../../models/listing.dart';

// Each saved ID with its listing. The listing is null if it was sold or taken down.
final savedListingsProvider = FutureProvider.autoDispose<List<(String, Listing?)>>((ref) async {
  final ids = await ref.watch(savedIdsProvider.future);
  final repo = ref.watch(listingRepositoryProvider);
  final listings = await Future.wait(ids.map(repo.getListing));
  return [for (var i = 0; i < ids.length; i++) (ids[i], listings[i])];
});

const maxCompare = 3;

// Screen 7. Saved homes. Pick 2 or 3 to compare.
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  final Set<String> _picked = {};

  void _togglePick(String id) {
    setState(() {
      if (_picked.contains(id)) {
        _picked.remove(id);
      } else if (_picked.length < maxCompare) {
        _picked.add(id);
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('You can compare up to 3 homes.')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedListingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved homes')),
      body: saved.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const CenteredMessage("Couldn't load your saved homes. Check your internet connection."),
        data: (items) {
          // Forget picks for homes that were unsaved.
          _picked.removeWhere((id) => !items.any((item) => item.$1 == id));
          if (items.isEmpty) {
            return const CenteredMessage('No saved homes yet. Tap the heart on a home to save it.');
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Tick 2 or 3 homes to compare them side by side.'),
              ),
              for (final (id, listing) in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: listing == null ? _GoneTile(listingId: id) : _savedCard(listing),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: _picked.length < 2
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: () => context.push('/compare?ids=${_picked.join(',')}'),
                  icon: const Icon(Icons.compare_arrows),
                  label: Text('Compare (${_picked.length})'),
                ),
              ),
            ),
    );
  }

  Widget _savedCard(Listing listing) {
    final id = listing.id!;
    return ListingCard(
      listing: listing,
      onTap: () => context.push('/listing/$id'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: _picked.contains(id),
            onChanged: (_) => _togglePick(id),
            semanticLabel: 'Pick to compare',
          ),
          SaveButton(listingId: id),
        ],
      ),
    );
  }
}

// A saved home that was sold or taken down.
class _GoneTile extends ConsumerWidget {
  const _GoneTile({required this.listingId});
  final String listingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.home_outlined),
        title: const Text("This home isn't for sale anymore"),
        trailing: TextButton(
          onPressed: () {
            final uid = ref.read(authRepositoryProvider).currentUser?.uid;
            if (uid != null) ref.read(savedRepositoryProvider).unsave(uid, listingId);
          },
          child: const Text('Remove'),
        ),
      ),
    );
  }
}
