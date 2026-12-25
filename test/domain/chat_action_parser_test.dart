import 'package:bookkeeping/domain/chat/entities/chat_action.dart';
import 'package:bookkeeping/domain/chat/parsers/chat_action_parser.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses query and record actions from model json', () {
    final query = ChatActionParser.parse(
      '```json\n{"intent":"query","reply":"本月支出如下","query":{"period":"month","category":"餐饮"}}\n```',
    );
    expect(query.intent, ChatIntent.query);
    expect(query.query?.category, '餐饮');

    final record = ChatActionParser.parse(
      '{"intent":"record","reply":"记下了","record":{"type":"expense","amountYuan":"18.50","merchant":"面馆","account":"微信"}}',
    );
    expect(record.intent, ChatIntent.record);
    expect(record.record?.amountYuan, '18.50');
    expect(record.record?.type, TransactionType.expense);
  });

  test('falls back to plain chat when the model returns prose', () {
    final action = ChatActionParser.parse('本月支出 18.50');
    expect(action.intent, ChatIntent.chat);
    expect(action.reply, '本月支出 18.50');
  });
}
