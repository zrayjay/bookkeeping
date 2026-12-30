import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/entities/period_bill.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/ledger_calculator.dart';
import '../../domain/ledger/services/period_bill_calculator.dart';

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
  AddManualEntry(this._repository, this._clock, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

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
        (command.counterAccountId == null ||
            command.counterAccountId == command.accountId)) {
      return const Failure(
        AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式'),
      );
    }
    final refs = await _validateRefs(
      repository: _repository,
      type: command.type,
      accountId: command.accountId,
      counterAccountId: command.counterAccountId,
      categoryId: command.categoryId,
    );
    if (refs != null) return Failure(refs);

    final now = _clock.now();
    final tx = LedgerTransaction(
      id: _uuid.v4(),
      type: command.type,
      amount: money,
      occurredAt: command.occurredAt,
      accountId: command.accountId,
      counterAccountId: command.counterAccountId,
      categoryId: command.categoryId,
      merchant: command.merchant.trim().isEmpty
          ? '未填写商户'
          : command.merchant.trim(),
      note: command.note.trim(),
      source: EntrySource.manual,
      fingerprint: 'manual-${_uuid.v4()}',
      createdAt: now,
      updatedAt: now,
    );
    await _repository.saveTransaction(tx);
    if (tx.merchant != '未填写商户') {
      await _repository.rememberCategory(tx.merchant, tx.categoryId);
    }
    await AppLog.info('ledger', '手动记账 ${tx.amount.formatYuan()}');
    return Success(tx);
  }
}

class UpdateTransactionCommand {
  const UpdateTransactionCommand({
    required this.id,
    required this.type,
    required this.amountYuan,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.note,
    required this.occurredAt,
    this.counterAccountId,
  });

  final String id;
  final TransactionType type;
  final String amountYuan;
  final String accountId;
  final String? counterAccountId;
  final String categoryId;
  final String merchant;
  final String note;
  final DateTime occurredAt;
}

class UpdateTransaction {
  UpdateTransaction(this._repository, this._clock);

  final LedgerRepository _repository;
  final Clock _clock;

  Future<Result<LedgerTransaction>> call(
    UpdateTransactionCommand command,
  ) async {
    final existing = await _repository.findTransaction(command.id);
    if (existing == null) {
      return const Failure(AppFailure(FailureCode.notFound, '记录不存在'));
    }
    final amount = Money.parseYuan(command.amountYuan);
    if (amount is Failure<Money>) {
      return Failure(amount.failure);
    }
    final money = amount.requireValue;
    if (money.fen <= 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
    }
    if (command.type == TransactionType.transfer &&
        (command.counterAccountId == null ||
            command.counterAccountId == command.accountId)) {
      return const Failure(
        AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式'),
      );
    }

    final refs = await _validateRefs(
      repository: _repository,
      type: command.type,
      accountId: command.accountId,
      counterAccountId: command.counterAccountId,
      categoryId: command.categoryId,
    );
    if (refs != null) return Failure(refs);

    final merchant = command.merchant.trim().isEmpty
        ? '未填写商户'
        : command.merchant.trim();
    final updated = existing.copyWith(
      type: command.type,
      amount: money,
      occurredAt: command.occurredAt,
      accountId: command.accountId,
      counterAccountId: command.type == TransactionType.transfer
          ? command.counterAccountId
          : null,
      categoryId: command.categoryId,
      merchant: merchant,
      note: command.note.trim(),
      updatedAt: _editedAt(existing.createdAt, _clock.now()),
    );
    await _repository.saveTransaction(updated);
    if (updated.merchant != '未填写商户') {
      await _repository.rememberCategory(updated.merchant, updated.categoryId);
    }
    await AppLog.info('ledger', '修改账单 ${updated.amount.formatYuan()}');
    return Success(updated);
  }
}

Future<AppFailure?> _validateRefs({
  required LedgerRepository repository,
  required TransactionType type,
  required String accountId,
  required String? counterAccountId,
  required String categoryId,
}) async {
  final accounts = await repository.listAccounts();
  if (accounts.every((item) => item.id != accountId)) {
    return const AppFailure(FailureCode.invalidAccount, '请选择支付方式');
  }
  if (type == TransactionType.transfer) {
    if (counterAccountId == null ||
        accounts.every((item) => item.id != counterAccountId)) {
      return const AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式');
    }
  }
  final categories = await repository.listCategories();
  final category = categories.where((item) => item.id == categoryId);
  if (category.isEmpty) {
    return const AppFailure(FailureCode.invalidCategory, '请选择分类');
  }
  final expectedType = type == TransactionType.income
      ? TransactionType.income
      : TransactionType.expense;
  if (category.first.type != expectedType) {
    return const AppFailure(FailureCode.invalidCategory, '分类和收支类型不一致');
  }
  return null;
}

class DeleteTransaction {
  DeleteTransaction(this._repository);
  final LedgerRepository _repository;

  Future<void> call(String id) async {
    await _repository.deleteTransaction(id);
    await AppLog.info('ledger', '删除账单');
  }
}

DateTime _editedAt(DateTime createdAt, DateTime now) {
  if (now.isAfter(createdAt)) return now;
  return createdAt.add(const Duration(microseconds: 1));
}

class QueryLedger {
  QueryLedger(
    this._repository,
    this._clock, {
    LedgerCalculator? calculator,
    PeriodBillCalculator? periodBills,
  }) : _calculator = calculator ?? const LedgerCalculator(),
       _periodBills = periodBills ?? const PeriodBillCalculator();

  final LedgerRepository _repository;
  final Clock _clock;
  final LedgerCalculator _calculator;
  final PeriodBillCalculator _periodBills;

  Future<LedgerSummary> summary({DateTime? month}) async {
    final transactions = await _repository.listTransactions();
    final categories = await _repository.listCategories();
    return _calculator.summarize(
      transactions: transactions,
      categories: categories,
      now: _clock.now(),
      selectedMonth: month,
    );
  }

  Future<MonthlyBillSummary> monthlyBills({required int year}) async {
    return _periodBills.monthly(
      transactions: await _repository.listTransactions(),
      year: year,
      now: _clock.now(),
    );
  }

  Future<AnnualBillSummary> annualBills() async {
    return _periodBills.annual(
      transactions: await _repository.listTransactions(),
      now: _clock.now(),
    );
  }

  Future<List<LedgerTransaction>> transactions() =>
      _repository.listTransactions();
}
