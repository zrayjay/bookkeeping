import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/payment_method_assignment_policy.dart';

class ReaccountTransactionsCommand {
  const ReaccountTransactionsCommand({
    required this.ids,
    required this.accountId,
  });

  final List<String> ids;
  final String accountId;
}

class ReaccountTransactionsResult {
  const ReaccountTransactionsResult({
    required this.updated,
    required this.skipped,
    required this.skippedTransfers,
  });

  final int updated;
  final int skipped;
  final int skippedTransfers;
}

class ReaccountTransactions {
  ReaccountTransactions(
    this._repository,
    this._clock, {
    PaymentMethodAssignmentPolicy? policy,
  }) : _policy = policy ?? const PaymentMethodAssignmentPolicy();

  final LedgerRepository _repository;
  final Clock _clock;
  final PaymentMethodAssignmentPolicy _policy;

  Future<Result<ReaccountTransactionsResult>> call(
    ReaccountTransactionsCommand command,
  ) async {
    if (command.ids.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '请先选择账单'));
    }
    try {
      final accounts = await _repository.listAccounts();
      Account? account;
      for (final item in accounts) {
        if (item.id == command.accountId) {
          account = item;
          break;
        }
      }
      if (account == null) {
        return const Failure(AppFailure(FailureCode.invalidAccount, '请选择支付方式'));
      }

      final selected = <LedgerTransaction>[];
      var missing = 0;
      final seen = <String>{};
      for (final id in command.ids) {
        if (!seen.add(id)) continue;
        final existing = await _repository.findTransaction(id);
        if (existing == null) {
          missing += 1;
          continue;
        }
        selected.add(existing);
      }
      if (selected.isEmpty) {
        return const Failure(AppFailure(FailureCode.notFound, '选中的账单已经不在了'));
      }

      final changeable = _policy.changeable(selected);
      if (changeable.isEmpty) {
        return const Failure(AppFailure(FailureCode.invalidEntry, '选中的都是转账，请单笔修改'));
      }

      final now = _clock.now();
      final updated = <LedgerTransaction>[];
      var skipped = 0;
      for (final tx in changeable) {
        if (tx.accountId == account.id) {
          skipped += 1;
          continue;
        }
        updated.add(tx.copyWith(accountId: account.id, updatedAt: _editedAt(tx.createdAt, now)));
      }
      if (updated.isNotEmpty) {
        await _repository.saveTransactions(updated);
      }
      final skippedTransfers = _policy.transferCount(selected);
      await AppLog.info('ledger', '批量改支付方式 ${updated.length} 笔');
      return Success(
        ReaccountTransactionsResult(
          updated: updated.length,
          skipped: skipped + skippedTransfers + missing,
          skippedTransfers: skippedTransfers,
        ),
      );
    } catch (error, stack) {
      await AppLog.error('ledger', '批量改支付方式失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '改支付方式失败，账本未改动'));
    }
  }
}

DateTime _editedAt(DateTime createdAt, DateTime now) {
  if (now.isAfter(createdAt)) return now;
  return createdAt.add(const Duration(microseconds: 1));
}
