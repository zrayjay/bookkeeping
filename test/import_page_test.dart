import 'dart:convert';

import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/domain/ledger/import/import_file_picker.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/features/settings/import_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePicker implements ImportFilePicker {
  @override
  Future<PickedImportFile?> pick() async {
    return PickedImportFile(
      name: 'bill.csv',
      bytes: utf8.encode('日期,类型,金额,分类,账户,商户\n2026-12-21,支出,16.00,餐饮,微信,面馆\n'),
    );
  }
}

void main() {
  testWidgets('import page shows template columns and preview after picking a file', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Excel 表格怎么填'), findsOneWidget);
    expect(find.text('日期'), findsOneWidget);
    expect(find.text('转入账户'), findsOneWidget);

    await tester.tap(find.text('选择 Excel 或 CSV'));
    await tester.pumpAndSettle();

    expect(find.text('bill.csv'), findsOneWidget);
    expect(find.text('可导入'), findsWidgets);
    expect(find.textContaining('面馆'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('导入 1 笔'), findsOneWidget);

    await tester.tap(find.text('导入 1 笔'));
    await tester.pumpAndSettle();
    expect(await repo.listTransactions(), hasLength(1));
  });
}
