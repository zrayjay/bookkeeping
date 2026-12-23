import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses yuan into fen and formats back', () {
    final money = Money.parseYuan('9.90');
    expect(money, isA<Success<Money>>());
    expect(money.requireValue.fen, 990);
    expect(money.requireValue.formatYuan(), '¥9.90');
  });

  test('rejects invalid amount', () {
    final money = Money.parseYuan('abc');
    expect(money.isFailure, isTrue);
  });

  test('rejects oversized digit strings instead of throwing', () {
    final money = Money.parseYuan('100010730120261221001481169061');
    expect(money.isFailure, isTrue);
  });
}
