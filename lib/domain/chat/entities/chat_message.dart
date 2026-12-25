import 'chat_tool.dart';
import 'chat_turn.dart';

enum ChatRole { system, user, assistant, tool }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.imagePath,
    this.imagePaths = const [],
    this.turn,
    this.toolCalls = const [],
    this.toolCallId,
    this.name,
  });

  final ChatRole role;
  final String content;
  final String? imagePath;
  final List<String> imagePaths;
  final ChatTurn? turn;
  final List<ChatToolCall> toolCalls;
  final String? toolCallId;
  final String? name;

  bool get isUser => role == ChatRole.user;

  List<String> get allImagePaths {
    if (imagePaths.isNotEmpty) {
      return [
        for (final path in imagePaths)
          if (path.trim().isNotEmpty) path,
      ];
    }
    final path = imagePath?.trim() ?? '';
    return path.isEmpty ? const [] : [path];
  }

  ChatMessage copyWith({
    String? content,
    ChatTurn? turn,
    bool clearTurn = false,
    bool clearImage = false,
  }) {
    return ChatMessage(
      role: role,
      content: content ?? this.content,
      imagePath: clearImage ? null : imagePath,
      imagePaths: clearImage ? const [] : imagePaths,
      turn: clearTurn ? null : turn ?? this.turn,
      toolCalls: toolCalls,
      toolCallId: toolCallId,
      name: name,
    );
  }
}
