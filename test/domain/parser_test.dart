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
}
