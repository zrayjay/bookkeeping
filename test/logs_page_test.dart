import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/logging/app_log.dart';
import 'package:bookkeeping/core/logging/log_entry.dart';
import 'package:bookkeeping/core/logging/log_level.dart';
import 'package:bookkeeping/features/settings/logs_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_app_log_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('logs page shows capped retention hint and can filter errors', (tester) async {
    final store = InMemoryAppLogStore();
    AppLog.store = store;
    await store.append(
      LogEntry(
        time: DateTime(2026, 12, 23, 10, 20),
        level: LogLevel.info,
        tag: 'ledger',
        message: '手动记账 12.00',
      ),
    );
    await store.append(
      LogEntry(
        time: DateTime(2026, 12, 23, 10, 21),
        level: LogLevel.error,
        tag: 'capture',
        message: '截图识别失败',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLogStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LogsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('只保留最近 800 条'), findsOneWidget);
    expect(find.text('手动记账 12.00'), findsOneWidget);
    expect(find.text('截图识别失败'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '错误'));
    await tester.pumpAndSettle();
    expect(find.text('截图识别失败'), findsOneWidget);
    expect(find.text('手动记账 12.00'), findsNothing);
  });
}
