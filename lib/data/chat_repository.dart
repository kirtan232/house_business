import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/chat.dart';
import '../models/listing.dart';

class ChatFailure implements Exception {
  const ChatFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class ChatRepository {
  // Makes the chat for this home if it doesn't exist yet, and returns its ID.
  Future<String> openThread(Listing listing, String buyerId);
  Stream<List<ChatThread>> watchThreads(String uid);
  Stream<ChatThread?> watchThread(String threadId);
  Stream<List<ChatMessage>> watchMessages(String threadId);
  Future<void> send(String threadId, String senderId, String text);

  // People this user blocked. The rules stop them from sending messages.
  Stream<List<String>> watchBlocked(String uid);
  Future<void> block(String uid, String otherUid);
  Future<void> unblock(String uid, String otherUid);
}

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => FirebaseChatRepository(FirebaseFirestore.instance),
);

class FirebaseChatRepository implements ChatRepository {
  FirebaseChatRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _threads => _db.collection('threads');

  @override
  Future<String> openThread(Listing listing, String buyerId) async {
    final id = ChatThread.idFor(listing.id!, buyerId);
    try {
      final doc = await _threads.doc(id).get();
      if (!doc.exists) {
        await _threads.doc(id).set({
          'listingId': listing.id,
          'listingTitle': listing.title,
          'buyerId': buyerId,
          'sellerId': listing.sellerId,
          'participants': [buyerId, listing.sellerId],
          'createdAt': FieldValue.serverTimestamp(),
          'lastMessageAt': FieldValue.serverTimestamp(),
        });
      }
      return id;
    } on FirebaseException catch (e) {
      debugPrint('[chat] open failed: ${e.code}');
      throw const ChatFailure("Couldn't start the chat. Check your internet connection.");
    }
  }

  @override
  Stream<List<ChatThread>> watchThreads(String uid) => _threads
      .where('participants', arrayContains: uid)
      .orderBy('lastMessageAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map((d) => ChatThread.fromMap(d.id, d.data())).nonNulls.toList());

  @override
  Stream<ChatThread?> watchThread(String threadId) =>
      _threads.doc(threadId).snapshots().map((d) => ChatThread.fromMap(d.id, d.data()));

  @override
  Stream<List<ChatMessage>> watchMessages(String threadId) => _threads
      .doc(threadId)
      .collection('messages')
      .orderBy('createdAt')
      .snapshots()
      .map((snap) => snap.docs.map((d) => ChatMessage.fromMap(d.id, d.data())).toList());

  @override
  Future<void> send(String threadId, String senderId, String text) async {
    try {
      await _threads.doc(threadId).collection('messages').add({
        'senderId': senderId,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      debugPrint('[chat] send failed: ${e.code}');
      // The rules say no when the other person blocked you.
      throw ChatFailure(e.code == 'permission-denied'
          ? "You can't send messages to this person."
          : "Message didn't send. Check your internet connection.");
    }
  }

  CollectionReference<Map<String, dynamic>> _blocked(String uid) =>
      _db.collection('users').doc(uid).collection('blocked');

  @override
  Stream<List<String>> watchBlocked(String uid) =>
      _blocked(uid).snapshots().map((snap) => snap.docs.map((d) => d.id).toList());

  @override
  Future<void> block(String uid, String otherUid) =>
      _blocked(uid).doc(otherUid).set({'blockedAt': FieldValue.serverTimestamp()});

  @override
  Future<void> unblock(String uid, String otherUid) => _blocked(uid).doc(otherUid).delete();
}
