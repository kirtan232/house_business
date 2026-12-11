import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_repository.dart';
import '../../data/saved_repository.dart';
import '../settings.dart';

// Heart that saves or unsaves a home.
class SaveButton extends ConsumerWidget {
  const SaveButton({super.key, required this.listingId, this.color});

  final String listingId;
  final Color? color; // white on top of photos

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedIdsProvider).value?.contains(listingId) ?? false;

    return IconButton(
      tooltip: saved ? 'Remove from saved' : 'Save',
      icon: Icon(saved ? Icons.favorite : Icons.favorite_border),
      color: saved ? Colors.red : color,
      onPressed: () {
        final uid = ref.read(authRepositoryProvider).currentUser?.uid;
        if (uid == null) return;
        playTapSound(ref);
        final repo = ref.read(savedRepositoryProvider);
        final change = saved ? repo.unsave(uid, listingId) : repo.save(uid, listingId);
        change.catchError((Object _) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text("Couldn't update saved homes. Try again.")));
          }
        });
      },
    );
  }
}
