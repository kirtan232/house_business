import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

enum ViewingStatus {
  requested('Waiting for seller'),
  confirmed('Confirmed'),
  declined('Declined'),
  cancelled('Cancelled');

  const ViewingStatus(this.label);
  final String label;
}

// A booked time to see a home. Made by the bookViewing Cloud Function.
class Viewing {
  const Viewing({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.buyerId,
    required this.sellerId,
    required this.start,
    required this.end,
    required this.status,
  });

  final String id;
  final String listingId;
  final String listingTitle;
  final String buyerId;
  final String sellerId;
  final DateTime start;
  final DateTime end;
  final ViewingStatus status;

  bool get isPast => end.isBefore(DateTime.now());

  static Viewing? fromMap(String id, Map<String, dynamic> data) {
    final status = ViewingStatus.values.asNameMap()[data['status']];
    final start = data['start'];
    final end = data['end'];
    if (status == null || start is! Timestamp || end is! Timestamp) return null;
    return Viewing(
      id: id,
      listingId: data['listingId'] as String? ?? '',
      listingTitle: data['listingTitle'] as String? ?? 'A home',
      buyerId: data['buyerId'] as String? ?? '',
      sellerId: data['sellerId'] as String? ?? '',
      start: start.toDate(),
      end: end.toDate(),
      status: status,
    );
  }
}
