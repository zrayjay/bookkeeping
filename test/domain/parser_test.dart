import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/parsers/parser_registry.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registry = ParserRegistry();
  final now = DateTime(2026, 12, 22, 12);

  test('uses paid amount instead of original price', () {
    const text = RecognizedText(
      fullText: '支付宝\n支付成功\n瑞幸咖啡\n¥9.90\n原价 ¥16.10\n优惠 ¥6.20',
      lines: ['支付宝', '支付成功', '瑞幸咖啡', '¥9.90', '原价 ¥16.10', '优惠 ¥6.20'],
    );
    final result = registry.parse(text, now);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue.amount.fen, 990);
    expect(result.requireValue.merchant, '瑞幸咖啡');
    expect(result.requireValue.type, TransactionType.expense);
  });

  test('rejects failed payment page', () {
    const text = RecognizedText(
      fullText: '微信支付\n支付失败\n¥28.00',
      lines: ['微信支付', '支付失败', '¥28.00'],
    );
    final result = registry.parse(text, now);
    expect(result.isFailure, isTrue);
  });

  test('parses wechat pay detail with transaction id and signed amount', () {
    const lines = [
      '主页',
      '16:14',
      '当前状态',
      '|支付方式',
      '支付时间',
      '交易单号',
      '湛江烧腊',
      '收款方备注 二维码收款',
      '交易脹务',
      '扫二维码付款-给卢国荣',
      '-17.00',
      '支付成功',
      '浦发銀行储蓋卡(5931)',
      '2026年12月21日19:21:03',
      '30',
      '对订单有疑惑',
      '100010730120261221001481169061',
      'E发起群收款',
      '464',
      '|本服务由财付通提供',
      '四留言',
      'O交易详羊惰',
    ];
    final result = registry.parse(
      RecognizedText(fullText: lines.join('\n'), lines: lines),
      now,
    );
    expect(result.isSuccess, isTrue);
    expect(result.requireValue.amount.fen, 1700);
    expect(result.requireValue.merchant, '湛江烧腊');
    expect(result.requireValue.channel, '微信');
    expect(result.requireValue.type, TransactionType.expense);
    expect(result.requireValue.occurredAt, DateTime(2026, 12, 21, 19, 21, 3));
  });
}
