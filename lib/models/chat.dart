import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

// One chat between a buyer and the seller about one listing.
// The ID is {listingId}_{buyerId}, so a buyer has one chat per home.
class ChatThread {
  const ChatThread({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.buyerId,
    required this.sellerId,
    this.lastMessage,
    this.lastMessageAt,
  });

  final String id;
  final String listingId;
  final String listingTitle;
  final String buyerId;
  final String sellerId;
  final String? lastMessage; // filled in by the Cloud Function
  final DateTime? lastMessageAt;

  String otherPerson(String myUid) => myUid == buyerId ? sellerId : buyerId;

  static String idFor(String listingId, String buyerId) => '${listingId}_$buyerId';

  static ChatThread? fromMap(String id, Map<String, dynamic>? data) {
    if (data == null) return null;
    return ChatThread(
      id: id,
      listingId: data['listingId'] as String? ?? '',
      listingTitle: data['listingTitle'] as String? ?? 'A home',
      buyerId: data['buyerId'] as String? ?? '',
      sellerId: data['sellerId'] as String? ?? '',
      lastMessage: data['lastMessage'] as String?,
      lastMessageAt: (data['lastMessageAt'] as Timestamp?)?.toDate(),
    );
  }
}

class ChatMessage {
  const ChatMessage({required this.id, required this.senderId, required this.text, this.sentAt});

  final String id;
  final String senderId;
  final String text;
  final DateTime? sentAt; // null for a moment while it's sending

  static ChatMessage fromMap(String id, Map<String, dynamic> data) => ChatMessage(
        id: id,
        senderId: data['senderId'] as String? ?? '',
        text: data['text'] as String? ?? '',
        sentAt: (data['createdAt'] as Timestamp?)?.toDate(),
      );
}
