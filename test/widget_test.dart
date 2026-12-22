import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app boots to ledger shell', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: const BookkeepingApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('总账'), findsWidgets);
    expect(find.text('本月结余'), findsOneWidget);
  });
}
