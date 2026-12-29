import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../core/time/local_time.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/entities/recurring_rule.dart';
import '../../domain/ledger/entities/transaction_query.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';
import '../../domain/ledger/services/recurring_schedule_policy.dart';

class SaveRecurringRuleCommand {
  const SaveRecurringRuleCommand({
    this.id,
    required this.type,
    required this.amountYuan,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.note,
    required this.frequency,
    required this.startAt,
    this.counterAccountId,
    this.interval = 1,
    this.endAt,
    this.enabled = true,
    this.autoPost = false,
  });

  final String? id;
  final TransactionType type;
  final String amountYuan;
  final String accountId;
  final String? counterAccountId;
  final String categoryId;
  final String merchant;
  final String note;
  final RecurringFrequency frequency;
  final int interval;
  final DateTime startAt;
  final DateTime? endAt;
  final bool enabled;
  final bool autoPost;
}

class SaveRecurringRule {
  SaveRecurringRule(
    this._rules,
    this._ledger,
    this._clock, {
    RecurringSchedulePolicy? schedule,
    Uuid? uuid,
  })  : _schedule = schedule ?? const RecurringSchedulePolicy(),
        _uuid = uuid ?? const Uuid();

  final RecurringRuleRepository _rules;
  final LedgerRepository _ledger;
  final Clock _clock;
  final RecurringSchedulePolicy _schedule;
  final Uuid _uuid;

  Future<Result<RecurringRule>> call(SaveRecurringRuleCommand command) async {
    final amount = Money.parseYuan(command.amountYuan);
    if (amount is Failure<Money>) return Failure(amount.failure);
    if (amount.requireValue.fen <= 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
    }
    if (command.type == TransactionType.refund) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '周期账不支持退款'));
    }
    if (command.type != TransactionType.expense &&
        command.type != TransactionType.income &&
        command.type != TransactionType.transfer) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '周期账类型无效'));
    }
    if (command.interval < 1 || command.interval > 30) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '周期间隔需要在 1 到 30 之间'));
    }
    if (_schedule.dateOnly(command.startAt).isBefore(DateTime(transactionQueryEarliest, 1, 1))) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '开始日期不能早于 2020 年'));
    }
    if (command.type == TransactionType.transfer &&
        (command.counterAccountId == null || command.counterAccountId == command.accountId)) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式'));
    }
    final refs = await _validateRefs(command);
    if (refs != null) return Failure(refs);
    if (command.endAt != null &&
        _schedule.dateOnly(command.endAt!).isBefore(_schedule.dateOnly(command.startAt))) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '结束日期不能早于开始日期'));
    }

    final now = _clock.now();
    final existing = command.id == null ? null : await _rules.find(command.id!);
    if (command.id != null && existing == null) {
      return const Failure(AppFailure(FailureCode.notFound, '周期账不存在'));
    }
    final merchant = command.merchant.trim().isEmpty ? '未填写商户' : command.merchant.trim();
    final draft = RecurringRule(
      id: existing?.id ?? 'recurring_${_uuid.v4()}',
      type: command.type,
      amountFen: amount.requireValue.fen,
      accountId: command.accountId,
      counterAccountId: command.type == TransactionType.transfer ? command.counterAccountId : null,
      categoryId: command.categoryId,
      merchant: merchant,
      note: command.note.trim(),
      frequency: command.frequency,
      interval: command.interval,
      anchorDay: _schedule.dateOnly(command.startAt).day,
      anchorMonth: command.frequency == RecurringFrequency.yearly
          ? _schedule.dateOnly(command.startAt).month
          : null,
      weekday: command.frequency == RecurringFrequency.weekly
          ? _schedule.dateOnly(command.startAt).weekday
          : null,
      nextDueAt: existing != null &&
              _schedule.dateOnly(command.startAt) == _schedule.dateOnly(existing.nextDueAt)
          ? existing.nextDueAt
          : _schedule.dateOnly(command.startAt),
      endAt: command.endAt == null ? null : _schedule.dateOnly(command.endAt!),
      enabled: command.enabled,
      autoPost: command.autoPost,
      lastPostedAt: existing?.lastPostedAt,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await _rules.save(draft);
    await AppLog.info('recurring', existing == null ? '新增周期账 $merchant' : '修改周期账 $merchant');
    return Success(draft);
  }

  Future<AppFailure?> _validateRefs(SaveRecurringRuleCommand command) async {
    final accounts = await _ledger.listAccounts();
    if (accounts.every((item) => item.id != command.accountId)) {
      return const AppFailure(FailureCode.invalidAccount, '请选择支付方式');
    }
    if (command.type == TransactionType.transfer &&
        accounts.every((item) => item.id != command.counterAccountId)) {
      return const AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式');
    }
    final categories = await _ledger.listCategories();
    final category = categories.where((item) => item.id == command.categoryId);
    if (category.isEmpty) {
      return const AppFailure(FailureCode.invalidCategory, '请选择分类');
    }
    final expected = command.type == TransactionType.income
        ? TransactionType.income
        : TransactionType.expense;
    if (category.first.type != expected) {
      return const AppFailure(FailureCode.invalidCategory, '分类和收支类型不一致');
    }
    return null;
  }
}

class DeleteRecurringRule {
  DeleteRecurringRule(this._rules);

  final RecurringRuleRepository _rules;

  Future<Result<void>> call(String id) async {
    final existing = await _rules.find(id);
    if (existing == null) {
      return const Failure(AppFailure(FailureCode.notFound, '周期账不存在'));
    }
    await _rules.delete(id);
    await AppLog.info('recurring', '删除周期账 ${existing.merchant}');
    return const Success(null);
  }
}

class ListDueRecurringBills {
  ListDueRecurringBills(
    this._rules,
    this._clock, {
    RecurringSchedulePolicy? schedule,
  }) : _schedule = schedule ?? const RecurringSchedulePolicy();

  final RecurringRuleRepository _rules;
  final Clock _clock;
  final RecurringSchedulePolicy _schedule;

  Future<List<RecurringDueItem>> call() async {
    final now = _clock.now();
    final items = <RecurringDueItem>[];
    for (final rule in await _rules.list()) {
      for (final due in _schedule.dueOccurrences(rule, now)) {
        items.add(RecurringDueItem(rule: rule, dueAt: due));
      }
    }
    return items;
  }
}

class PostDueRecurringBills {
  PostDueRecurringBills(
    this._rules,
    this._ledger,
    this._clock, {
    RecurringSchedulePolicy? schedule,
    Uuid? uuid,
  })  : _schedule = schedule ?? const RecurringSchedulePolicy(),
        _uuid = uuid ?? const Uuid();

  final RecurringRuleRepository _rules;
  final LedgerRepository _ledger;
  final Clock _clock;
  final RecurringSchedulePolicy _schedule;
  final Uuid _uuid;

  Future<Result<int>> call({bool autoOnly = false, String? ruleId, DateTime? dueAt}) async {
    try {
      if (dueAt != null && (ruleId == null || ruleId.isEmpty)) {
        return const Failure(AppFailure(FailureCode.invalidEntry, '入账单期周期账需要指定规则'));
      }
      if (ruleId != null) {
        final target = await _rules.find(ruleId);
        if (target == null) {
          return const Failure(AppFailure(FailureCode.notFound, '周期账不存在'));
        }
        if (!target.enabled) {
          return const Failure(AppFailure(FailureCode.invalidEntry, '周期账已停用'));
        }
      }
      var posted = 0;
      final now = _clock.now();
      for (final rule in await _rules.list()) {
        if (ruleId != null && rule.id != ruleId) continue;
        if (!rule.enabled) continue;
        if (autoOnly && !rule.autoPost) continue;
        final dues = dueAt == null
            ? _schedule.dueOccurrences(rule, now)
            : [_schedule.dateOnly(dueAt)];
        var current = rule;
        for (final due in dues) {
          if (dueAt != null && _schedule.dateOnly(current.nextDueAt) != due) {
            return const Failure(AppFailure(FailureCode.invalidEntry, '只能入账当前到期的一期'));
          }
          if (isAfterToday(_schedule.occurredAt(due), now)) {
            if (dueAt != null) {
              return const Failure(AppFailure(FailureCode.invalidEntry, '还没到入账日期'));
            }
            continue;
          }
          final fingerprint = recurringFingerprint(current.id, due);
          final existing = await _ledger.findByFingerprint(fingerprint);
          if (existing.isEmpty) {
            final tx = LedgerTransaction(
              id: _uuid.v4(),
              type: current.type,
              amount: Money.fromFen(current.amountFen),
              occurredAt: _schedule.occurredAt(due),
              accountId: current.accountId,
              counterAccountId: current.counterAccountId,
              categoryId: current.categoryId,
              merchant: current.merchant,
              note: current.note.isEmpty ? '来自周期账' : current.note,
              source: EntrySource.recurring,
              fingerprint: fingerprint,
              createdAt: now,
              updatedAt: now,
            );
            await _ledger.saveTransaction(tx);
            posted += 1;
          }
          current = _advance(current, due, now);
          await _rules.save(current);
          if (dueAt != null) break;
        }
      }
      if (posted > 0) {
        await AppLog.info('recurring', '周期账入账 $posted 笔');
      }
      return Success(posted);
    } catch (error, stack) {
      await AppLog.error('recurring', '周期账入账失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '周期账入账失败'));
    }
  }

  RecurringRule _advance(RecurringRule rule, DateTime due, DateTime now) {
    final next = _schedule.advance(rule, due);
    final ended = _schedule.ended(rule, next);
    return rule.copyWith(
      nextDueAt: next,
      lastPostedAt: _schedule.occurredAt(due),
      enabled: ended ? false : rule.enabled,
      updatedAt: now,
    );
  }
}

class SkipDueRecurringBill {
  SkipDueRecurringBill(
    this._rules,
    this._clock, {
    RecurringSchedulePolicy? schedule,
  }) : _schedule = schedule ?? const RecurringSchedulePolicy();

  final RecurringRuleRepository _rules;
  final Clock _clock;
  final RecurringSchedulePolicy _schedule;

  Future<Result<void>> call({required String ruleId, required DateTime dueAt}) async {
    final rule = await _rules.find(ruleId);
    if (rule == null) {
      return const Failure(AppFailure(FailureCode.notFound, '周期账不存在'));
    }
    if (!rule.enabled) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '周期账已停用'));
    }
    final due = _schedule.dateOnly(dueAt);
    if (_schedule.dateOnly(rule.nextDueAt) != due) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '只能跳过当前到期的一期'));
    }
    final now = _clock.now();
    if (isAfterToday(_schedule.occurredAt(due), now)) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '还没到可跳过的日期'));
    }
    final next = _schedule.advance(rule, due);
    await _rules.save(
      rule.copyWith(
        nextDueAt: next,
        enabled: _schedule.ended(rule, next) ? false : rule.enabled,
        updatedAt: now,
      ),
    );
    await AppLog.info('recurring', '跳过周期账 ${rule.merchant}');
    return const Success(null);
  }
}
