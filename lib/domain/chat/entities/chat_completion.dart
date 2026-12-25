import 'chat_tool.dart';

class ChatCompletion {
  const ChatCompletion({
    required this.content,
    this.toolCalls = const [],
  });

  final String content;
  final List<ChatToolCall> toolCalls;

  bool get hasToolCalls => toolCalls.isNotEmpty;
}
