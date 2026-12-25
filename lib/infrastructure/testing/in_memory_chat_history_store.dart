import '../../domain/chat/chat_history_codec.dart';
import '../../domain/chat/entities/chat_message.dart';
import '../../domain/chat/ports/chat_history_store.dart';

class InMemoryChatHistoryStore implements ChatHistoryStore {
  List<ChatMessage> _messages = const [];

  @override
  Future<List<ChatMessage>> load() async => List.of(_messages);

  @override
  Future<void> save(List<ChatMessage> messages) async {
    _messages = ChatHistoryCodec.bound(messages);
  }

  @override
  Future<void> clear() async {
    _messages = const [];
  }
}
