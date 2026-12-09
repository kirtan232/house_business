import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/settings.dart';
import '../../core/widgets/centered_message.dart';
import '../../data/auth_repository.dart';
import '../../data/chat_repository.dart';
import '../../data/user_repository.dart';
import '../../models/chat.dart';

final threadProvider = StreamProvider.autoDispose.family<ChatThread?, String>(
  (ref, id) => ref.watch(chatRepositoryProvider).watchThread(id),
);

final messagesProvider = StreamProvider.autoDispose.family<List<ChatMessage>, String>(
  (ref, id) => ref.watch(chatRepositoryProvider).watchMessages(id),
);

// People the logged in user blocked.
final blockedProvider = StreamProvider.autoDispose<List<String>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return ref.watch(chatRepositoryProvider).watchBlocked(uid);
});

// Screen 10. Chat with the buyer or seller about one home.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.threadId});

  final String threadId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _send(String myUid) async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    playTapSound(ref);
    try {
      await ref.read(chatRepositoryProvider).send(widget.threadId, myUid, text);
    } on ChatFailure catch (e) {
      _text.text = text; // put it back so they don't lose it
      if (mounted) _say(e.message);
    }
  }

  Future<void> _block(String myUid, String otherUid, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Block $name?'),
        content: const Text("They won't be able to send you messages. You can unblock them later."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Block')),
        ],
      ),
    );
    if (ok == true) await ref.read(chatRepositoryProvider).block(myUid, otherUid);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
    final thread = ref.watch(threadProvider(widget.threadId));

    return thread.when(
      loading: () => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: const CenteredMessage("This chat isn't available.")),
      data: (t) {
        if (t == null) {
          return Scaffold(appBar: AppBar(), body: const CenteredMessage("This chat isn't available."));
        }
        final otherUid = t.otherPerson(myUid);
        final name = ref.watch(userProfileProvider(otherUid)).value?.name ?? '...';
        final iBlocked = ref.watch(blockedProvider).value?.contains(otherUid) ?? false;
        final chat = ref.read(chatRepositoryProvider);

        return Scaffold(
          appBar: AppBar(
            title: InkWell(
              onTap: () => context.push('/listing/${t.listingId}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name),
                  Text(t.listingTitle, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            actions: [
              PopupMenuButton<String>(
                onSelected: (choice) => choice == 'block'
                    ? _block(myUid, otherUid, name)
                    : chat.unblock(myUid, otherUid),
                itemBuilder: (_) => [
                  iBlocked
                      ? const PopupMenuItem(value: 'unblock', child: Text('Unblock'))
                      : const PopupMenuItem(value: 'block', child: Text('Block')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              if (iBlocked)
                Container(
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.errorContainer,
                  padding: const EdgeInsets.all(12),
                  child: Text("You blocked $name. They can't send you messages."),
                ),
              Expanded(child: _Messages(threadId: widget.threadId, myUid: myUid)),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          maxLength: 2000,
                          minLines: 1,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(hintText: 'Write a message', counterText: ''),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Send',
                        icon: const Icon(Icons.send),
                        onPressed: () => _send(myUid),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Messages extends ConsumerWidget {
  const _Messages({required this.threadId, required this.myUid});
  final String threadId;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(messagesProvider(threadId));
    final colors = Theme.of(context).colorScheme;

    return messages.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => const CenteredMessage("Couldn't load messages."),
      data: (list) {
        if (list.isEmpty) return const CenteredMessage('Say hi and ask about the home.');
        // reverse: true keeps the newest message at the bottom, next to the text box.
        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final m = list[list.length - 1 - i];
            final mine = m.senderId == myUid;
            return Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: mine ? colors.primaryContainer : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(m.text),
                    Text(m.sentAt == null ? 'Sending...' : formatChatTime(m.sentAt!),
                        style: Theme.of(context).textTheme.labelSmall),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
