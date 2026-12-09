import 'dart:async';

import 'package:house_business/data/chat_repository.dart';
import 'package:house_business/models/chat.dart';
import 'package:house_business/models/listing.dart';

// Chats in memory. Sending is blocked the same way the rules block it.
class FakeChatRepository implements ChatRepository {
  final Map<String, ChatThread> threads = {};
  final Map<String, List<ChatMessage>> messages = {};
  final Map<String, List<String>> blocked = {}; // uid -> people they blocked
  final _changes = StreamController<void>.broadcast();
  var _nextId = 1;

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Future<String> openThread(Listing listing, String buyerId) async {
    final id = ChatThread.idFor(listing.id!, buyerId);
    threads[id] ??= ChatThread(
      id: id,
      listingId: listing.id!,
      listingTitle: listing.title,
      buyerId: buyerId,
      sellerId: listing.sellerId,
      lastMessageAt: DateTime.now(),
    );
    _changes.add(null);
    return id;
  }

  @override
  Stream<List<ChatThread>> watchThreads(String uid) => _watch(() => threads.values
      .where((t) => t.buyerId == uid || t.sellerId == uid)
      .toList()
    ..sort((a, b) => b.lastMessageAt!.compareTo(a.lastMessageAt!)));

  @override
  Stream<ChatThread?> watchThread(String threadId) => _watch(() => threads[threadId]);

  @override
  Stream<List<ChatMessage>> watchMessages(String threadId) => _watch(() => List.of(messages[threadId] ?? const []));

  @override
  Future<void> send(String threadId, String senderId, String text) async {
    final other = threads[threadId]!.otherPerson(senderId);
    if (blocked[other]?.contains(senderId) ?? false) {
      throw const ChatFailure("You can't send messages to this person.");
    }
    (messages[threadId] ??= []).add(
      ChatMessage(id: 'm${_nextId++}', senderId: senderId, text: text, sentAt: DateTime.now()),
    );
    _changes.add(null);
  }

  @override
  Stream<List<String>> watchBlocked(String uid) => _watch(() => List.of(blocked[uid] ?? const []));

  @override
  Future<void> block(String uid, String otherUid) async {
    (blocked[uid] ??= []).add(otherUid);
    _changes.add(null);
  }

  @override
  Future<void> unblock(String uid, String otherUid) async {
    blocked[uid]?.remove(otherUid);
    _changes.add(null);
  }
}
