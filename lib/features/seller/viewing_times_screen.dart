import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/widgets/centered_message.dart';
import '../../data/listing_repository.dart';
import '../../data/slot_repository.dart';
import '../../models/viewing_slot.dart';

final upcomingSlotsProvider = StreamProvider.autoDispose.family<List<ViewingSlot>, String>(
  (ref, listingId) => ref.watch(slotRepositoryProvider).watchUpcoming(listingId),
);

// The seller adds times they're free. Buyers pick one of these to book a viewing.
class ViewingTimesScreen extends ConsumerWidget {
  const ViewingTimesScreen({super.key, required this.listingId});

  final String listingId;

  void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _addTime(BuildContext context, WidgetRef ref) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 1)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
      helpText: 'Pick a day',
    );
    if (date == null || !context.mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      helpText: 'Start time',
    );
    if (time == null || !context.mounted) return;

    final length = await showDialog<Duration>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('How long?'),
        children: [
          for (final d in slotLengths)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, d),
              child: Text(d.inMinutes == 60 ? '1 hour' : '${d.inMinutes} min'),
            ),
        ],
      ),
    );
    if (length == null || !context.mounted) return;

    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final end = start.add(length);
    final existing = ref.read(upcomingSlotsProvider(listingId)).value ?? const [];
    final problem = slotProblem(start, end, existing);
    if (problem != null) {
      _say(context, problem);
      return;
    }
    try {
      await ref.read(slotRepositoryProvider).addSlot(listingId, start, end);
    } on ListingFailure catch (e) {
      if (context.mounted) _say(context, e.message);
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, ViewingSlot slot) async {
    try {
      await ref.read(slotRepositoryProvider).deleteSlot(listingId, slot.id);
    } on ListingFailure catch (e) {
      if (context.mounted) _say(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = ref.watch(upcomingSlotsProvider(listingId));

    return Scaffold(
      appBar: AppBar(title: const Text('Viewing times')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addTime(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add time'),
      ),
      body: slots.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const CenteredMessage("Couldn't load the viewing times. Check your internet connection."),
        data: (list) {
          if (list.isEmpty) {
            return const CenteredMessage("No viewing times yet. Add times you're free, and buyers can book one.");
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88), // room for the button
            children: [
              for (final slot in list)
                ListTile(
                  leading: Icon(slot.booked ? Icons.event_available : Icons.event_outlined),
                  title: Text(formatSlot(slot.start, slot.end)),
                  subtitle: Text(slot.booked ? 'Booked by a buyer' : 'Open'),
                  trailing: slot.booked
                      ? null
                      : IconButton(
                          tooltip: 'Remove time',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(context, ref, slot),
                        ),
                ),
            ],
          );
        },
      ),
    );
  }
}
