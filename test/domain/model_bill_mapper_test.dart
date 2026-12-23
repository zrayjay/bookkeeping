import 'package:bookkeeping/domain/capture/parsers/model_bill_mapper.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fallback = DateTime(2026, 12, 22, 12);

  test('maps model json into a bill', () {
    const raw = '''
```json
{"type":"expense","amountYuan":"20.82","merchant":"淘宝闪购","occurredAt":"2026-12-21T11:02:09","channel":"支付宝","categoryHint":"餐饮美食","needsReview":false}
```
''';
    final result = ModelBillMapper.parse(raw, fallback);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue.amount.fen, 2082);
    expect(result.requireValue.merchant, '淘宝闪购');
    expect(result.requireValue.channel, '支付宝');
    expect(result.requireValue.type, TransactionType.expense);
    expect(result.requireValue.categoryHint, '餐饮美食');
    expect(result.requireValue.occurredAt, DateTime(2026, 12, 21, 11, 2, 9));
  });

  test('rejects model output without amount', () {
    final result = ModelBillMapper.parse('{"type":"expense","merchant":"淘宝闪购"}', fallback);
    expect(result.isFailure, isTrue);
  });
}
