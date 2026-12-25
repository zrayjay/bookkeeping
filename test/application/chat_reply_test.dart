import 'package:bookkeeping/application/chat/chat_reply.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('strips markdown and internal ledger notes from replies', () {
    expect(
      ChatReply.plainText('**本月支出**\n本地计算结果：支出 12.00\n结余 8.00'),
      '本月支出\n结余 8.00',
    );
  });

  test('blocks fake completed writes when nothing was mutated', () {
    expect(
      ChatReply.safe('已记入午餐 20.00', mutated: false),
      '这次没有真正写入账本。请再说一次要做的操作。',
    );
    expect(
      ChatReply.safe('已记入午餐 20.00', mutated: true),
      '已记入午餐 20.00',
    );
  });
}
