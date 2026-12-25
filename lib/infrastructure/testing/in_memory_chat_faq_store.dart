import '../../domain/chat/entities/chat_faq.dart';
import '../../domain/chat/ports/chat_faq_store.dart';

class InMemoryChatFaqStore implements ChatFaqStore {
  InMemoryChatFaqStore([List<ChatFaq>? faqs]) : _faqs = List.of(faqs ?? ChatFaq.defaults);

  List<ChatFaq> _faqs;

  @override
  Future<List<ChatFaq>> load() async => List.of(_faqs);

  @override
  Future<void> save(List<ChatFaq> faqs) async {
    _faqs = List.of(faqs);
  }
}
