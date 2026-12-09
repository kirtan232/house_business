import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../data/viewing_repository.dart';
import '../../models/listing.dart';
import '../seller/viewing_times_screen.dart';

// Bottom sheet with the seller's open times. Tap one to book it.
class BookViewingSheet extends ConsumerStatefulWidget {
  const BookViewingSheet({super.key, required this.listing});

  final Listing listing;

  @override
  ConsumerState<BookViewingSheet> createState() => _BookViewingSheetState();
}

class _BookViewingSheetState extends ConsumerState<BookViewingSheet> {
  bool _booking = false;

  Future<void> _book(String slotId, String when) async {
    setState(() => _booking = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(viewingRepositoryProvider).book(widget.listing.id!, slotId);
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
        content: Text('Viewing requested for $when. The seller will confirm it. See it in the Viewings tab.'),
      ));
    } on ViewingFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slots = ref.watch(upcomingSlotsProvider(widget.listing.id!));
    final open = slots.value?.where((s) => !s.booked).toList() ?? const [];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pick a time to see this home', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (slots.isLoading)
              const Center(child: CircularProgressIndicator())
            else if (open.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No open times right now. Message the seller to ask for one.'),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final slot in open)
                      ListTile(
                        leading: const Icon(Icons.event_available),
                        title: Text(formatSlot(slot.start, slot.end)),
                        enabled: !_booking,
                        onTap: () => _book(slot.id, formatSlot(slot.start, slot.end)),
                      ),
                  ],
                ),
              ),
            if (_booking) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
