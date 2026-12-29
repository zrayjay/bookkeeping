import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_csv_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('csv export includes header and escaped merchant names', () {
    final csv = const LedgerCsvExporter().export(
      accounts: const [Account(id: 'cash', name: '现金', sortOrder: 1)],
      categories: const [
        Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
      ],
      transactions: [
        LedgerTransaction(
          id: '1',
          type: TransactionType.expense,
          amount: const Money.fromFen(1250),
          occurredAt: DateTime(2026, 12, 8, 12),
          accountId: 'cash',
          categoryId: 'food',
          merchant: '面馆,分店',
          note: '午餐',
          source: EntrySource.manual,
          fingerprint: 'a',
          createdAt: DateTime(2026, 12, 8),
          updatedAt: DateTime(2026, 12, 8),
        ),
      ],
    );

    expect(csv.split('\n').first, '日期,类型,金额,分类,支付方式,转入方式,商户,备注,来源');
    expect(csv, contains('"面馆,分店"'));
    expect(csv, contains('12.50'));
  });
}
