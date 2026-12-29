import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/core/money/privacy_money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('privacy mask hides yuan amounts and mixed labels', () {
    const money = Money.fromFen(1250);
    expect(privacyYuan(money, hidden: false), '12.50');
    expect(privacyYuan(money, hidden: true), '****');
    expect(privacyYuan(money, hidden: true, withSymbol: true), '****');
    expect(privacyText('支出 ¥12.50，收入 6.66', hidden: true), '支出 ****，收入 ****');
    expect(
      privacyText('支出 ¥12.50，收入 6.66', hidden: false),
      '支出 ¥12.50，收入 6.66',
    );
  });
}
