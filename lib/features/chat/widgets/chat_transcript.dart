import 'package:flutter/material.dart';

import '../../../core/widgets/loading/inline_loading.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../inbox/inbox_page.dart';
import '../chat_session.dart';
import 'chat_bubbles.dart';

class ChatTranscript extends StatelessWidget {
  const ChatTranscript({
    super.key,
    required this.session,
    required this.scroll,
    required this.skills,
    required this.assistantName,
    required this.bottomInset,
  });

  final ChatSession session;
  final ScrollController scroll;
  final List<ChatSkill> skills;
  final String assistantName;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session.transcriptTick,
      builder: (context, _) {
        if (session.loadingHistory) {
          return const Center(child: InlineLoading());
        }
        if (session.messages.isEmpty) {
          return ChatEmptyState(
            skills: skills,
            assistantName: assistantName,
            bottomInset: bottomInset,
          );
        }
        return ListView.builder(
          controller: scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 20),
          itemCount: session.messages.length + (session.sending ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= session.messages.length) {
              return const ChatTypingBubble();
            }
            final message = session.messages[index];
            return RepaintBoundary(
              child: ChatBubble(
                key: ValueKey('chat-$index-${message.role.name}'),
                message: message,
                onOpenInbox: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const InboxPage()),
                  );
                },
                onConfirm: message.turn?.pending == null
                    ? null
                    : () => session.confirmPending(index),
                onCancel: message.turn?.pending == null
                    ? null
                    : () => session.cancelPending(index),
              ),
            );
          },
        );
      },
    );
  }
}
