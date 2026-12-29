import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/features/ledger/ledger_manage_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<InMemoryLedgerRepository> seededRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final now = DateTime.now();
    await AddManualEntry(repo, FixedClock(now)).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '16.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '美团外卖',
        note: '午饭',
        occurredAt: DateTime(now.year, now.month, now.day, 12),
      ),
    );
    await AddManualEntry(repo, FixedClock(now)).call(
      AddManualEntryCommand(
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'bank',
        categoryId: 'salary',
        merchant: '公司',
        note: '',
        occurredAt: DateTime(now.year, now.month, now.day, 9),
      ),
    );
    return repo;
  }

  Future<void> pumpManage(WidgetTester tester, InMemoryLedgerRepository repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LedgerManagePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('search finds a merchant and empty query shows empty state', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    expect(find.text('美团外卖'), findsOneWidget);
    expect(find.text('公司'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '美团');
    await tester.pumpAndSettle();
    expect(find.text('美团外卖'), findsOneWidget);
    expect(find.text('公司'), findsNothing);

    await tester.enterText(find.byType(TextField), '不存在的商户');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的账单'), findsOneWidget);
  });

  testWidgets('mixed income and expense selection cannot recategorize together', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('改分类'));
    await tester.pumpAndSettle();

    expect(find.text('收入和支出要分开改'), findsOneWidget);
    expect(find.text('只选收入'), findsOneWidget);
    expect(find.text('只选支出'), findsOneWidget);
  });

  testWidgets('batch reaccount changes payment method', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('美团外卖'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('改支付方式'));
    await tester.pumpAndSettle();
    expect(find.text('下一步'), findsNothing);
    await tester.tap(find.text('微信'));
    await tester.pumpAndSettle();
    expect(find.textContaining('将 1 笔改到 微信'), findsOneWidget);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();

    final saved = (await repo.listTransactions()).firstWhere((item) => item.merchant == '美团外卖');
    expect(saved.accountId, 'wechat');
  });

  testWidgets('invalid amount range keeps filters so the user can recover', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.ensureVisible(find.text('金额'));
    await tester.tap(find.text('金额'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '最低金额'), '100');
    await tester.enterText(find.widgetWithText(TextField, '最高金额'), '10');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.text('最低金额不能大于最高金额'), findsWidgets);
    expect(find.text('清除筛选'), findsOneWidget);
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('美团外卖'), findsOneWidget);
    expect(find.text('公司'), findsOneWidget);
  });

  testWidgets('invalid amount text keeps the sheet open', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.ensureVisible(find.text('金额'));
    await tester.tap(find.text('金额'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '最低金额'), 'abc');
    await tester.tap(find.text('确定'));
    await tester.pump();

    expect(find.text('请输入有效金额'), findsOneWidget);
    expect(find.text('金额范围'), findsOneWidget);
    expect(find.text('美团外卖'), findsOneWidget);
  });

  testWidgets('a filter that hides a selected bill drops it from the selection', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsWidgets);

    await tester.tap(find.text('类型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsWidgets);
    expect(find.text('美团外卖'), findsOneWidget);
    expect(find.text('公司'), findsNothing);
  });

  testWidgets('changing a still-matching filter keeps the current selection', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('美团外卖'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsWidgets);

    await tester.tap(find.text('类型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsWidgets);
    expect(find.text('美团外卖'), findsOneWidget);
  });

  testWidgets('mixed recategorize shortcut keeps only income bills and continues', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('改分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('只选收入'));
    await tester.pumpAndSettle();

    expect(find.text('选择分类'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('工资')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.textContaining('将 1 笔改到 工资'), findsOneWidget);
  });

  testWidgets('custom date range is picked in one sheet', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(find.text('选择日期范围'), findsOneWidget);
    expect(find.text('选择日期'), findsNothing);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('选择日期范围'), findsNothing);
    expect(find.text('美团外卖'), findsOneWidget);
    expect(find.text('公司'), findsOneWidget);
  });

  testWidgets('system back exits manage-page selection first', (tester) async {
    final repo = await seededRepo();
    await pumpManage(tester, repo);

    await tester.tap(find.text('选择'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 笔'), findsWidgets);

    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.text('账单整理'), findsOneWidget);
    expect(find.text('选择'), findsOneWidget);
  });
}
