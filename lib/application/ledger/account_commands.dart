import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/ledger/account_icon_keys.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';

class SaveAccount {
  SaveAccount(this._repository, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final Uuid _uuid;

  Future<Result<Account>> call({
    String? id,
    required String name,
    String? iconKey,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '请填写支付方式名称'));
    }
    if (trimmed.length > 12) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '支付方式名称最多 12 个字'));
    }

    final accounts = await _repository.listAccounts();
    final duplicated = accounts.any((item) => item.name == trimmed && item.id != id);
    if (duplicated) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '已有同名支付方式'));
    }

    if (id == null) {
      final resolvedIcon = _resolveIconKey(
        iconKey,
        fallback: defaultIconKeyForAccount(null, name: trimmed),
      );
      if (resolvedIcon == null) {
        return const Failure(AppFailure(FailureCode.invalidAccount, '请选择支付方式图标'));
      }
      final sortOrder = accounts.isEmpty
          ? 1
          : accounts.map((item) => item.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
      final created = Account(
        id: 'account_${_uuid.v4()}',
        name: trimmed,
        sortOrder: sortOrder,
        iconKey: resolvedIcon,
      );
      await _repository.saveAccount(created);
      await AppLog.info('account', '新增支付方式 $trimmed');
      return Success(created);
    }

    final existing = accounts.where((item) => item.id == id);
    if (existing.isEmpty) {
      return const Failure(AppFailure(FailureCode.notFound, '支付方式不存在'));
    }
    final current = existing.first;
    final resolvedIcon = iconKey == null
        ? resolvedAccountIconKey(iconKey: current.iconKey, accountId: current.id, name: trimmed)
        : _resolveIconKey(iconKey, fallback: current.iconKey);
    if (resolvedIcon == null) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '请选择支付方式图标'));
    }
    final updated = Account(
      id: current.id,
      name: trimmed,
      sortOrder: current.sortOrder,
      iconKey: resolvedIcon,
    );
    await _repository.saveAccount(updated);
    await AppLog.info('account', '更新支付方式 $trimmed');
    return Success(updated);
  }
}

class DeleteAccount {
  DeleteAccount(this._repository, {RecurringRuleRepository? recurringRules})
      : _recurringRules = recurringRules;

  final LedgerRepository _repository;
  final RecurringRuleRepository? _recurringRules;

  Future<Result<void>> call(String id) async {
    final accounts = await _repository.listAccounts();
    final existing = accounts.where((item) => item.id == id);
    if (existing.isEmpty) {
      return const Failure(AppFailure(FailureCode.notFound, '支付方式不存在'));
    }
    if (accounts.length <= 1) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '至少保留一个支付方式'));
    }
    final current = existing.first;
    if (accounts.length <= 2) {
      final transactions = await _repository.listTransactions();
      final drafts = await _repository.listDrafts();
      final blocked = transactions.any(
            (tx) =>
                tx.type == TransactionType.transfer &&
                (tx.accountId == id || tx.counterAccountId == id),
          ) ||
          drafts.any((draft) => draft.counterAccountId == id || (draft.type == TransactionType.transfer && draft.accountId == id));
      if (blocked) {
        return const Failure(AppFailure(FailureCode.invalidAccount, '还有转账用到这个支付方式，请先保留至少两个支付方式'));
      }
    }
    final replacement = _replacementFor(current, accounts);
    await _repository.deleteAccount(id, replacementId: replacement.id);
    await _recurringRules?.reassignAccount(id, replacement.id);
    await _repairTransferRules();
    await AppLog.info('account', '删除支付方式 ${current.name}');
    return const Success(null);
  }

  Future<void> _repairTransferRules() async {
    final rules = _recurringRules;
    if (rules == null) return;
    final remaining = await _repository.listAccounts();
    for (final rule in await rules.list()) {
      if (rule.type != TransactionType.transfer) continue;
      if (rule.counterAccountId != null && rule.counterAccountId != rule.accountId) continue;
      final others = remaining.where((item) => item.id != rule.accountId).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      if (others.isEmpty) {
        await rules.save(rule.copyWith(enabled: false, counterAccountId: null));
        continue;
      }
      await rules.save(rule.copyWith(counterAccountId: others.first.id));
    }
  }

  Account _replacementFor(Account current, List<Account> accounts) {
    for (final item in accounts) {
      if (item.id == 'cash' && item.id != current.id) {
        return item;
      }
    }
    return accounts.firstWhere((item) => item.id != current.id);
  }
}

class ReorderAccounts {
  ReorderAccounts(this._repository);

  final LedgerRepository _repository;

  Future<Result<void>> call(List<String> orderedIds) async {
    final accounts = await _repository.listAccounts()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    if (orderedIds.length != accounts.length || orderedIds.toSet().length != orderedIds.length) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '支付方式排序无效'));
    }
    final byId = {for (final item in accounts) item.id: item};
    if (orderedIds.any((id) => !byId.containsKey(id))) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '支付方式排序无效'));
    }
    final slots = accounts.map((item) => item.sortOrder).toList();
    for (var i = 0; i < orderedIds.length; i++) {
      final item = byId[orderedIds[i]]!;
      if (item.sortOrder == slots[i]) continue;
      await _repository.saveAccount(
        Account(id: item.id, name: item.name, sortOrder: slots[i], iconKey: item.iconKey),
      );
    }
    return const Success(null);
  }
}

String? _resolveIconKey(String? iconKey, {required String fallback}) {
  final value = (iconKey ?? fallback).trim();
  if (value.isEmpty) return null;
  return isKnownAccountIcon(value) ? value : resolveAccountIconKey(value);
}
