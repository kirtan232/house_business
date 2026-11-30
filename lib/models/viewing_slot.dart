import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

// A time the seller is free to show the home. Stored in listings/{id}/slots.
// Only the bookViewing Cloud Function changes a slot to booked.
class ViewingSlot {
  const ViewingSlot({required this.id, required this.start, required this.end, this.booked = false});

  final String id;
  final DateTime start;
  final DateTime end;
  final bool booked;

  static ViewingSlot? fromMap(String id, Map<String, dynamic>? data) {
    final start = data?['start'];
    final end = data?['end'];
    if (start is! Timestamp || end is! Timestamp) return null;
    return ViewingSlot(id: id, start: start.toDate(), end: end.toDate(), booked: data!['status'] == 'booked');
  }
}

// Lengths the seller can pick for a viewing.
const slotLengths = [Duration(minutes: 30), Duration(minutes: 45), Duration(hours: 1)];

// Checks a new time before saving. Returns a message, or null if it's fine.
String? slotProblem(DateTime start, DateTime end, List<ViewingSlot> existing, {DateTime? now}) {
  final current = now ?? DateTime.now();
  if (!start.isAfter(current.add(const Duration(minutes: 30)))) {
    return 'Pick a time at least 30 minutes from now.';
  }
  if (start.isAfter(current.add(const Duration(days: 90)))) {
    return 'Pick a time in the next 90 days.';
  }
  // Two slots overlap when each one starts before the other ends.
  final clash = existing.any((s) => start.isBefore(s.end) && s.start.isBefore(end));
  if (clash) return 'That overlaps another viewing time.';
  return null;
}
