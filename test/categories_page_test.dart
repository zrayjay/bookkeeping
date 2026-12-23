import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/features/settings/categories_page.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('can add and rename a custom category', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CategoriesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('餐饮'), findsOneWidget);
    await tester.tap(find.text('新增分类'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '宠物');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('宠物'), 200);
    expect(find.text('宠物'), findsOneWidget);

    await tester.tap(find.text('宠物'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '猫粮');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('猫粮'), findsOneWidget);
    expect(find.text('宠物'), findsNothing);
  });

  testWidgets('reorders categories by long-pressing the drag handle', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CategoriesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
    expect(find.byIcon(Icons.drag_indicator_rounded), findsWidgets);

    final foodHandle = find.descendant(
      of: find.ancestor(of: find.text('餐饮'), matching: find.byType(Row)),
      matching: find.byIcon(Icons.drag_indicator_rounded),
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
}
