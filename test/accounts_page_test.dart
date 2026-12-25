import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/features/settings/accounts_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('can add and rename a custom account', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AccountsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('微信'), findsOneWidget);
    await tester.tap(find.text('新增支付方式'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '信用卡');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect(find.text('信用卡'), findsOneWidget);

    await tester.tap(find.text('信用卡'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '招行卡');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('招行卡'), findsOneWidget);
    expect(find.text('信用卡'), findsNothing);
  });
}
