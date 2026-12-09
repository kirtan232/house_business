import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/widgets/centered_message.dart';
import '../../data/auth_repository.dart';
import '../../data/chat_repository.dart';
import '../../data/user_repository.dart';
import '../../models/chat.dart';

final threadsProvider = StreamProvider.autoDispose<List<ChatThread>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return ref.watch(chatRepositoryProvider).watchThreads(uid);
});

// Screen 9. All my chats, newest first.
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threads = ref.watch(threadsProvider);
    final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: threads.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const CenteredMessage("Couldn't load your chats. Check your internet connection."),
        data: (list) => list.isEmpty
            ? const CenteredMessage('No chats yet. Tap Message on a home to talk to the seller.')
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) => _ThreadTile(thread: list[i], myUid: myUid),
              ),
      ),
    );
  }
}

class _ThreadTile extends ConsumerWidget {
  const _ThreadTile({required this.thread, required this.myUid});
  final ChatThread thread;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = ref.watch(userProfileProvider(thread.otherPerson(myUid))).value;
    final photo = other?.photoUrl;
    final iAmBuyer = thread.buyerId == myUid;

    return ListTile(
      leading: CircleAvatar(
        backgroundImage: photo == null ? null : NetworkImage(photo),
        child: photo == null ? const Icon(Icons.person) : null,
      ),
      title: Text(other?.name ?? '...'),
      subtitle: Text(
        thread.lastMessage ?? '${iAmBuyer ? 'You asked about' : 'Asking about'} ${thread.listingTitle}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: thread.lastMessageAt == null ? null : Text(formatChatTime(thread.lastMessageAt!)),
      onTap: () => context.push('/chat/${thread.id}'),
    );
  }
}
