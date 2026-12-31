import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/account_choice_chip.dart';
import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const wechat = Account(
    id: 'wechat',
    name: '微信',
    sortOrder: 1,
    iconKey: 'wechat',
  );
  const cash = Account(id: 'cash', name: '现金', sortOrder: 2, iconKey: 'cash');

  Future<void> pumpChip(WidgetTester tester, Widget chip) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: Center(child: chip)),
      ),
    );
    await tester.pumpAndSettle();
  }

  ChoiceChip inner(WidgetTester tester, String label) =>
      tester.widget<ChoiceChip>(
        find.descendant(
          of: find.widgetWithText(AccountChoiceChip, label),
          matching: find.byType(ChoiceChip),
        ),
      );

  testWidgets('a pickable chip keeps the usual look and reacts to taps', (
    tester,
  ) async {
    var taps = 0;
    await pumpChip(
      tester,
      AccountChoiceChip(
        account: wechat,
        selected: false,
        onSelected: (_) => taps++,
      ),
    );

    expect(inner(tester, '微信').labelStyle?.color, isNull);
    expect(inner(tester, '微信').onSelected, isNotNull);
    await tester.tap(find.text('微信'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('a blocked chip is greyed out and ignores taps', (tester) async {
    var taps = 0;
    await pumpChip(
      tester,
      AccountChoiceChip(
        account: cash,
        selected: false,
        blocked: true,
        onSelected: (_) => taps++,
      ),
    );

    expect(inner(tester, '现金').labelStyle?.color, AppTheme.muted);
    expect(inner(tester, '现金').onSelected, isNull);
    // 禁用的 chip 不接点击，框架会提示「没点中」，这正是要的结果。
    await tester.tap(find.text('现金'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, 0);
  });

  testWidgets('blocked and pickable chips take the same room', (tester) async {
    await pumpChip(
      tester,
      const Wrap(
        children: [
          AccountChoiceChip(
            account: wechat,
            selected: false,
            onSelected: _noop,
          ),
          AccountChoiceChip(
            account: wechat,
            selected: false,
            blocked: true,
            onSelected: _noop,
          ),
        ],
      ),
    );

    final pickable = tester.getRect(
      find.widgetWithText(AccountChoiceChip, '微信').first,
    );
    final blocked = tester.getRect(
      find.widgetWithText(AccountChoiceChip, '微信').last,
    );
    expect(blocked.size, pickable.size);
  });
}

void _noop(bool _) {}
