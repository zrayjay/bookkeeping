import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/category_commands.dart';
import 'package:bookkeeping/features/settings/categories_page.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCategories(WidgetTester tester, InMemoryLedgerRepository repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          recurringRuleRepositoryProvider.overrideWithValue(InMemoryRecurringRuleRepository()),
          categoryBudgetStoreProvider.overrideWithValue(InMemoryCategoryBudgetStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CategoriesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('can add and rename a custom category', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);

    expect(find.text('餐饮'), findsOneWidget);
    await tester.tap(find.text('+ 添加分类'));
    await tester.pumpAndSettle();
    expect(find.text('添加支出分类'), findsOneWidget);
    expect(find.text('娱乐'), findsOneWidget);
    expect(find.byTooltip('游戏'), findsOneWidget);
    expect(find.byIcon(Icons.sports_esports_rounded), findsWidgets);
    await tester.enterText(find.byType(TextField), '宠物');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('宠物（自定义）'), 200);
    expect(find.text('宠物（自定义）'), findsOneWidget);
    expect((await repo.listCategories()).firstWhere((item) => item.name == '宠物').iconKey, 'game');

    await tester.tap(find.text('宠物（自定义）'));
    await tester.pumpAndSettle();
    expect(find.text('编辑分类'), findsOneWidget);
    expect(find.text('删除'), findsNothing);
    await tester.enterText(find.byType(TextField), '猫粮');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('猫粮（自定义）'), findsOneWidget);
    expect(find.text('宠物（自定义）'), findsNothing);
  });

  testWidgets('reorders categories by long-pressing the drag handle', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);

    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
    expect(find.byIcon(Icons.drag_handle_rounded), findsWidgets);
    expect(find.byTooltip('删除分类'), findsWidgets);

    final foodHandle = find.descendant(
      of: find.ancestor(of: find.text('餐饮'), matching: find.byType(Row)),
      matching: find.byIcon(Icons.drag_handle_rounded),
    );
    final start = tester.getCenter(foodHandle);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(start + const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    final expenses = (await repo.listCategories()).where((item) => item.type == TransactionType.expense).toList();
    expect(expenses.first.id, 'transport');
    expect(find.text('餐饮'), findsOneWidget);
  });

  testWidgets('can pick a category icon when adding', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);
    await tester.tap(find.text('+ 添加分类'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '旅行');
    final planeIcon = find.byTooltip('飞机');
    await tester.scrollUntilVisible(planeIcon, 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(planeIcon);
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect((await repo.listCategories()).firstWhere((item) => item.name == '旅行').iconKey, 'flight');
  });

  testWidgets('deletes a category from the minus button without an action sheet', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);

    final foodDelete = find.descendant(
      of: find.ancestor(of: find.text('餐饮'), matching: find.byType(Row)),
      matching: find.byTooltip('删除分类'),
    );
    await tester.tap(foodDelete);
    await tester.pumpAndSettle();
    expect(find.text('删除「餐饮」？'), findsOneWidget);
    expect(find.text('编辑'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('餐饮'), findsNothing);
    expect((await repo.listCategories()).any((item) => item.id == 'food'), isFalse);
  });

  testWidgets('swipes left to reveal delete without opening an action sheet', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);

    await tester.drag(find.text('餐饮'), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('编辑'), findsNothing);
    expect(find.text('重命名'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除「餐饮」？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('餐饮'), findsOneWidget);
  });

  testWidgets('rejects empty and duplicate names on the editor page', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);
    await tester.tap(find.text('+ 添加分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect(find.text('请填写分类名称'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '餐饮');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect(find.text('已有同名分类'), findsOneWidget);
  });

  testWidgets('income add page defaults to the first icon and keeps last income category', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await pumpCategories(tester, repo);
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ 添加分类'));
    await tester.pumpAndSettle();
    expect(find.text('添加收入分类'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '兼职');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect((await repo.listCategories()).firstWhere((item) => item.name == '兼职').iconKey, 'game');

    await repo.deleteCategory('salary', replacementId: 'income_other');
    await repo.deleteCategory(
      (await repo.listCategories()).firstWhere((item) => item.name == '兼职').id,
      replacementId: 'income_other',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpCategories(tester, repo);
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(find.text('其他收入'), findsOneWidget);
    final lastDelete = find.descendant(
      of: find.ancestor(of: find.text('其他收入'), matching: find.byType(Row)),
      matching: find.byTooltip('删除分类'),
    );
    await tester.tap(lastDelete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('至少保留一个收入分类'), findsOneWidget);
    expect((await repo.listCategories()).any((item) => item.id == 'income_other'), isTrue);
  });

  testWidgets('tapping a custom category opens the editor and rows have no gear', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await SaveCategory(repo).call(name: '宠物', type: TransactionType.expense, iconKey: 'pets');
    await pumpCategories(tester, repo);
    expect(find.byTooltip('编辑分类'), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    await tester.tap(find.text('宠物（自定义）'));
    await tester.pumpAndSettle();
    expect(find.text('编辑分类'), findsOneWidget);
    expect(find.text('重命名'), findsNothing);
    expect(find.text('删除'), findsNothing);
  });
}
