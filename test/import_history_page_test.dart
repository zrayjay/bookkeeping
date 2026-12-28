import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/ledger/import_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/features/ledger/import_history_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('import history lists a batch and can undo unmodified bills', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    await CommitLedgerImport(repo, clock).call(preview.requireValue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportHistoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('a.csv'), findsOneWidget);
    expect(find.text('可撤销'), findsOneWidget);
    await tester.tap(find.text('撤销本次导入'));
    await tester.pumpAndSettle();
    expect(find.text('将删除这批还在账本中的 1 笔。'), findsOneWidget);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect(await repo.listTransactions(), isEmpty);
    expect(find.text('已撤销'), findsOneWidget);
  });

  testWidgets('empty import history shows the empty state', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportHistoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('还没有导入记录'), findsOneWidget);
  });

  testWidgets('partially edited import keeps modified bills unless checked', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final clock = FixedClock(DateTime(2026, 12, 23, 10));
    const table = SpreadsheetTable([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
      ['2026-12-21', '支出', '9.00', '餐饮', '微信', '便利店'],
    ]);
    final preview = await PreviewLedgerImport(repo, clock).call(fileName: 'a.csv', table: table);
    await CommitLedgerImport(repo, clock).call(preview.requireValue);
    final edited = (await repo.listTransactions()).firstWhere((item) => item.merchant == '面馆');
    await repo.saveTransaction(edited.copyWith(note: '改过', updatedAt: DateTime(2026, 12, 24, 9)));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportHistoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('部分已改'), findsOneWidget);
    await tester.tap(find.text('撤销本次导入'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已修改 1 笔默认保留'), findsOneWidget);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect((await repo.listTransactions()).single.merchant, '面馆');
    expect(find.text('部分已改'), findsOneWidget);
  });
}
