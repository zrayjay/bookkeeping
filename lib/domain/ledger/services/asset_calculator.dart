import '../../../core/money/money.dart';
import '../entities/account.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';

class AccountBalance {
  const AccountBalance({required this.account, required this.balance});

  final Account account;
  final Money balance;
}

class AssetCalculator {
  const AssetCalculator();

  List<AccountBalance> balances({
    required List<Account> accounts,
    required List<LedgerTransaction> transactions,
  }) {
    return [
      for (final account in accounts)
        AccountBalance(
          account: account,
          balance: Money.fromFen(_balanceFen(account.id, transactions)),
        ),
    ];
  }

  Money total(List<AccountBalance> items) {
    return Money.fromFen(items.fold<int>(0, (sum, item) => sum + item.balance.fen));
  }

  int _balanceFen(String accountId, List<LedgerTransaction> transactions) {
    var fen = 0;
    for (final tx in transactions) {
      switch (tx.type) {
        case TransactionType.income:
        case TransactionType.refund:
          if (tx.accountId == accountId) fen += tx.amount.fen;
        case TransactionType.expense:
          if (tx.accountId == accountId) fen -= tx.amount.fen;
        case TransactionType.transfer:
          if (tx.accountId == accountId) fen -= tx.amount.fen;
          if (tx.counterAccountId == accountId) fen += tx.amount.fen;
      }
    }
    return fen;
  }
}
