import '../entities/chat_message.dart';

abstract class ChatHistoryStore {
  Future<List<ChatMessage>> load();

  Future<void> save(List<ChatMessage> messages);

  Future<void> clear();
}
