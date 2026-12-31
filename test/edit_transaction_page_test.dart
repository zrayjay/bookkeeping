import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tapping a ledger row opens editor and saves changes', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '午餐馆',
        note: '',
        occurredAt: DateTime(2026, 12, 23, 12),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('午餐馆'));
    await tester.pumpAndSettle();
    expect(find.text('修改账单'), findsOneWidget);
    expect(find.text('保存修改'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '19.80');
    await tester.ensureVisible(find.text('交通'));
    await tester.tap(find.text('交通'));
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改账单'), findsNothing);
    expect(find.text('午餐馆'), findsOneWidget);
    expect(find.text('交通'), findsOneWidget);
    expect(find.text('−19.80'), findsOneWidget);

    final saved = (await repo.listTransactions()).single;
    expect(saved.amount.fen, 1980);
    expect(saved.categoryId, 'transport');
  });

  testWidgets('editing a bill can change its type from expense to income', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.00',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '午餐馆',
        note: '',
        occurredAt: DateTime(2026, 12, 23, 12),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('午餐馆'));
    await tester.pumpAndSettle();
    expect(find.text('修改账单'), findsOneWidget);
    expect(find.text('支出'), findsWidgets);
    expect(find.text('收入'), findsOneWidget);
    expect(find.text('转账'), findsOneWidget);

    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('工资'));
    await tester.tap(find.text('工资'));
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改账单'), findsNothing);
    expect(find.text('+12.00'), findsOneWidget);

    final saved = (await repo.listTransactions()).single;
    expect(saved.type, TransactionType.income);
    expect(saved.categoryId, 'salary');
  });

  testWidgets('changing expense to income does not silently keep or replace category', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await AddManualEntry(repo, FixedClock(DateTime(2026, 12, 23, 9))).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '12.00',
        accountId: 'cash',
        categoryId: 'transport',
        merchant: '地铁',
        note: '',
        occurredAt: DateTime(2026, 12, 23, 12),
      ),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('地铁'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改账单'), findsOneWidget);
    expect(find.text('请选择分类'), findsOneWidget);
    expect(
      tester.getRect(find.text('请选择分类')).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('保存修改')).top),
    );
    final saved = (await repo.listTransactions()).single;
    expect(saved.type, TransactionType.expense);
    expect(saved.categoryId, 'transport');
  });

  testWidgets('transfer target chips grey out the account transferred from', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 31, 9));
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.transfer,
        amountYuan: '5.00',
        accountId: 'wechat',
        counterAccountId: 'cash',
        categoryId: 'food',
        merchant: '',
        note: '',
        occurredAt: DateTime(2026, 12, 31, 8),
      ),
    );

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // 这个用例靠点 chip 改变选择，点空了必须当场失败，不能只警告。
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(clock),
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(),
          ),
          budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 打开这笔「微信 → 现金」的转账。
    await tester.tap(find.text('未填写商户'));
    await tester.pumpAndSettle();
    expect(find.text('修改账单'), findsOneWidget);

    // 「转入方式」在页面最下面，先把页面滚到底。分类的网格也能滚动，
    // 所以这里指定滚动的是页面本身。
    final page = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(find.text('转入方式'), 200, scrollable: page);

    // 「转入方式」下面的 chip。页面里只有转账会多出这一组。
    List<ChoiceChip> targets() {
      final top = tester.getRect(find.text('转入方式')).bottom;
      return tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((chip) => tester.getRect(find.byWidget(chip)).top >= top)
          .toList();
    }

    List<String> labels() =>
        targets().map((chip) => (chip.label as Text).data!).toList();
    // 点不动的那些（当前的转出账户）。
    List<String> blocked() => targets()
        .where((chip) => chip.onSelected == null)
        .map((chip) => (chip.label as Text).data!)
        .toList();
    List<String> picked() => targets()
        .where((chip) => chip.selected)
        .map((chip) => (chip.label as Text).data!)
        .toList();

    // 从微信转出：微信留在转入里但点不动、显示成灰色，选中的是现金。
    expect(labels(), ['微信', '支付宝', '现金', '银行卡']);
    expect(blocked(), ['微信']);
    expect(picked(), ['现金']);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '微信').last)
          .labelStyle
          ?.color,
      AppTheme.muted,
    );
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '现金').last)
          .labelStyle
          ?.color,
      isNull,
    );

    // 点置灰的微信没有反应。
    await tester.tap(find.widgetWithText(ChoiceChip, '微信').last);
    await tester.pumpAndSettle();
    expect(picked(), ['现金']);

    // 把转出改成现金：原来的转入正好是它自己，要清掉；
    // 置灰的换成现金，微信可以选了。
    final cashSource = find.widgetWithText(ChoiceChip, '现金').first;
    await tester.tap(cashSource);
    await tester.pumpAndSettle();
    expect(labels(), ['微信', '支付宝', '现金', '银行卡']);
    expect(blocked(), ['现金']);
    expect(picked(), isEmpty);

    // 再把转出选回微信：刚才清掉的转入不会自己回来，要重新选。
    await tester.tap(find.widgetWithText(ChoiceChip, '微信').first);
    await tester.pumpAndSettle();
    expect(blocked(), ['微信']);
    expect(picked(), isEmpty);

    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(find.text('转账需要选择不同的转入方式'), findsOneWidget);
    expect(find.text('修改账单'), findsOneWidget);
    expect((await repo.listTransactions()).single.counterAccountId, 'cash');
  });
}
