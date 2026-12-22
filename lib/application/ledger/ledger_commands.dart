import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/ledger_calculator.dart';

class AddManualEntryCommand {
  const AddManualEntryCommand({
    required this.type,
    required this.amountYuan,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.note,
    required this.occurredAt,
    this.counterAccountId,
  });

  final TransactionType type;
  final String amountYuan;
  final String accountId;
  final String? counterAccountId;
  final String categoryId;
  final String merchant;
  final String note;
  final DateTime occurredAt;
}

class AddManualEntry {
  AddManualEntry(this._repository, this._clock, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final Clock _clock;
  final Uuid _uuid;

  Future<Result<LedgerTransaction>> call(AddManualEntryCommand command) async {
    final amount = Money.parseYuan(command.amountYuan);
    if (amount is Failure<Money>) {
      return Failure(amount.failure);
    }
    final money = amount.requireValue;
    if (money.fen <= 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
    }
    if (command.type == TransactionType.transfer &&
        (command.counterAccountId == null || command.counterAccountId == command.accountId)) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入账户'));
    }

    final now = _clock.now();
    final tx = LedgerTransaction(
      id: _uuid.v4(),
      type: command.type,
      amount: money,
      occurredAt: command.occurredAt,
      accountId: command.accountId,
      counterAccountId: command.counterAccountId,
      categoryId: command.categoryId,
      merchant: command.merchant.trim().isEmpty ? '未填写商户' : command.merchant.trim(),
      note: command.note.trim(),
      source: EntrySource.manual,
      fingerprint: 'manual-${_uuid.v4()}',
      createdAt: now,
      updatedAt: now,
    );
    await _repository.saveTransaction(tx);
    if (command.merchant.trim().isNotEmpty) {
      await _repository.rememberCategory(tx.merchant, tx.categoryId);
    }
    return Success(tx);
  }
}

class UpdateTransaction {
  UpdateTransaction(this._repository, this._clock);

  final LedgerRepository _repository;
  final Clock _clock;

  Future<Result<LedgerTransaction>> call(LedgerTransaction transaction) async {
    final existing = await _repository.findTransaction(transaction.id);
    if (existing == null) {
      return const Failure(AppFailure(FailureCode.notFound, '记录不存在'));
    }
    final updated = transaction.copyWith(updatedAt: _clock.now());
    await _repository.saveTransaction(updated);
    if (updated.merchant.trim().isNotEmpty) {
      await _repository.rememberCategory(updated.merchant, updated.categoryId);
    }
    return Success(updated);
  }
}

class DeleteTransaction {
  DeleteTransaction(this._repository);
  final LedgerRepository _repository;

  Future<void> call(String id) => _repository.deleteTransaction(id);
}

class QueryLedger {
  QueryLedger(this._repository, this._clock, {LedgerCalculator? calculator})
      : _calculator = calculator ?? const LedgerCalculator();

  final LedgerRepository _repository;
  final Clock _clock;
  final LedgerCalculator _calculator;

  Future<LedgerSummary> summary() async {
    final transactions = await _repository.listTransactions();
    final categories = await _repository.listCategories();
    return _calculator.summarize(
      transactions: transactions,
      categories: categories,
      now: _clock.now(),
    );
  }

  Future<List<LedgerTransaction>> transactions() => _repository.listTransactions();
}
