import 'package:bookkeeping/application/ledger/ledger_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryLedgerRepository repo;
  late QueryLedger query;
  final clock = FixedClock(DateTime(2026, 5, 18, 9));

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    query = QueryLedger(repo, clock);
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.expense,
        amountYuan: '247.88',
        accountId: 'cash',
        categoryId: 'food',
        merchant: '面馆',
        note: '',
        occurredAt: DateTime(2026, 5, 3, 12),
      ),
    );
    await AddManualEntry(repo, clock).call(
      AddManualEntryCommand(
        type: TransactionType.income,
        amountYuan: '100.00',
        accountId: 'alipay',
        categoryId: 'salary',
        merchant: '工资',
        note: '',
        occurredAt: DateTime(2025, 12, 21, 9),
      ),
    );
  });

  test(
    'monthly bills use the requested year and current month cutoff',
    () async {
      final summary = await query.monthlyBills(year: 2026);

      expect(summary.year, 2026);
      expect(summary.months.map((item) => item.month), [5, 4, 3, 2, 1]);
      expect(summary.expense.fen, 24788);
      expect(summary.income.fen, 0);
      expect(summary.balance.fen, -24788);
    },
  );

  test('annual bills include earlier years and all-time totals', () async {
    final summary = await query.annualBills();

    expect(summary.years.map((item) => item.year), [2026, 2025]);
    expect(summary.years.first.expense.fen, 24788);
    expect(
      summary.years.firstWhere((item) => item.year == 2025).income.fen,
      10000,
    );
    expect(summary.income.fen, 10000);
    expect(summary.expense.fen, 24788);
    expect(summary.balance.fen, -14788);
  });
}
