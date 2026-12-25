import '../../../core/result/result.dart';
import '../entities/chat_completion.dart';
import '../entities/chat_message.dart';
import '../entities/chat_tool.dart';

abstract class ModelChatClient {
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  });
}
