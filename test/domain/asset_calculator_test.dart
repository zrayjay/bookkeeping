import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/services/asset_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('transfers move balance between accounts', () {
    const accounts = [
      Account(id: 'wechat', name: '微信', sortOrder: 1),
      Account(id: 'cash', name: '现金', sortOrder: 2),
    ];
    final at = DateTime(2026, 12, 22, 12);
    final balances = const AssetCalculator().balances(
      accounts: accounts,
      transactions: [
        LedgerTransaction(
          id: '1',
          type: TransactionType.transfer,
          amount: const Money.fromFen(2000),
          occurredAt: at,
          accountId: 'wechat',
          counterAccountId: 'cash',
          categoryId: 'other',
          merchant: '取现',
          note: '',
          source: EntrySource.manual,
          fingerprint: '1',
          createdAt: at,
          updatedAt: at,
        ),
      ],
    );

    expect(balances.firstWhere((item) => item.account.id == 'wechat').balance.fen, -2000);
    expect(balances.firstWhere((item) => item.account.id == 'cash').balance.fen, 2000);
    expect(const AssetCalculator().total(balances).fen, 0);
  });
}
