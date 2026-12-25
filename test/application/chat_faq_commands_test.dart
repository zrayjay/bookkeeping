import 'package:bookkeeping/application/chat/chat_faq_commands.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('can add rename reorder and delete chat faqs', () async {
    final store = InMemoryChatFaqStore(const []);
    final save = SaveChatFaq(store);
    final created = await save.call(text: '今天花了多少');
    expect(created.isSuccess, isTrue);

    final renamed = await save.call(id: created.requireValue.id, text: '今日支出多少');
    expect(renamed.requireValue.text, '今日支出多少');

    await save.call(text: '资产多少');
    final reorder = await ReorderChatFaqs(store).call([
      (await store.load()).last.id,
      created.requireValue.id,
    ]);
    expect(reorder.isSuccess, isTrue);
    expect((await store.load()).first.text, '资产多少');

    final deleted = await DeleteChatFaq(store).call(created.requireValue.id);
    expect(deleted.isSuccess, isTrue);
    expect((await store.load()).map((item) => item.text), ['资产多少']);
  });

  test('rejects empty or duplicated faq text', () async {
    final store = InMemoryChatFaqStore(ChatFaq.defaults);
    final save = SaveChatFaq(store);
    expect((await save.call(text: '   ')).isFailure, isTrue);
    expect((await save.call(text: '这个月花了多少')).failure.message, '已有相同的常见问题');
  });
}
