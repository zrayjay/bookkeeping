import '../entities/chat_faq.dart';

abstract class ChatFaqStore {
  Future<List<ChatFaq>> load();

  Future<void> save(List<ChatFaq> faqs);
}
