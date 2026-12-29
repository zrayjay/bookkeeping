import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/features/settings/accounts_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpAccounts(WidgetTester tester, InMemoryLedgerRepository repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          recurringRuleRepositoryProvider.overrideWithValue(InMemoryRecurringRuleRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AccountsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('can add and edit a custom account', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpAccounts(tester, repo);

    expect(find.text('微信'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-brand-wechat')), findsWidgets);
    expect(find.byKey(const ValueKey('account-brand-alipay')), findsWidgets);
    expect(find.byIcon(Icons.payments_rounded), findsWidgets);
    expect(find.byIcon(Icons.account_balance_rounded), findsWidgets);

    await tester.tap(find.text('新增支付方式'));
    await tester.pumpAndSettle();
    expect(find.text('常用'), findsOneWidget);
    expect(find.byTooltip('微信'), findsOneWidget);
    expect(find.byTooltip('支付宝'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-brand-wechat')), findsWidgets);
    expect(find.byKey(const ValueKey('account-brand-alipay')), findsWidgets);
    expect(find.byTooltip('信用卡'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '信用卡');
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect(find.text('信用卡'), findsOneWidget);
    expect((await repo.listAccounts()).firstWhere((item) => item.name == '信用卡').iconKey, 'credit');
    expect(find.byIcon(Icons.credit_card_rounded), findsWidgets);

    await tester.tap(find.text('信用卡'));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsNothing);
    expect(find.text('编辑支付方式'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '招行卡');
    final walletIcon = find.byTooltip('钱包');
    await tester.ensureVisible(walletIcon);
    await tester.tap(walletIcon);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('招行卡'), findsOneWidget);
    expect(find.text('信用卡'), findsNothing);
    expect((await repo.listAccounts()).firstWhere((item) => item.name == '招行卡').iconKey, 'wallet');
  });

  testWidgets('can pick a preset icon when adding an account', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpAccounts(tester, repo);

    await tester.tap(find.text('新增支付方式'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '交通卡');
    await tester.pumpAndSettle();
    final campusIcon = find.byTooltip('校园卡');
    await tester.ensureVisible(campusIcon);
    await tester.tap(campusIcon);
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect((await repo.listAccounts()).firstWhere((item) => item.name == '交通卡').iconKey, 'campus');
    expect(find.byIcon(Icons.school_rounded), findsWidgets);
  });

  testWidgets('deletes a payment method from the minus button without an action sheet', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpAccounts(tester, repo);

    final cashDelete = find.descendant(
      of: find.ancestor(of: find.text('现金'), matching: find.byType(Row)),
      matching: find.byTooltip('删除支付方式'),
    );
    await tester.tap(cashDelete);
    await tester.pumpAndSettle();
    expect(find.text('删除「现金」？'), findsOneWidget);
    expect(find.text('编辑'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('现金'), findsNothing);
    expect((await repo.listAccounts()).any((item) => item.id == 'cash'), isFalse);
  });

  testWidgets('swipes left to reveal delete without opening an action sheet', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpAccounts(tester, repo);

    await tester.drag(find.text('现金'), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('编辑'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除「现金」？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('现金'), findsOneWidget);
  });
}
