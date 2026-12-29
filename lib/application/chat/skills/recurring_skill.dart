import 'dart:convert';

import '../../../core/money/money.dart';
import '../../../core/result/result.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/local_time.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/entities/recurring_rule.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../../domain/ledger/repositories/recurring_rule_repository.dart';
import '../../../domain/ledger/services/recurring_schedule_policy.dart';
import '../../ledger/recurring_commands.dart';
import 'chat_name_match.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class RecurringSkill implements ChatSkillPlugin {
  RecurringSkill({
    required RecurringRuleRepository rules,
    required LedgerRepository ledger,
    required SaveRecurringRule saveRule,
    required ListDueRecurringBills listDue,
    required PostDueRecurringBills postDue,
    required Clock clock,
  })  : _rules = rules,
        _ledger = ledger,
        _saveRule = saveRule,
        _listDue = listDue,
        _postDue = postDue,
        _clock = clock,
        _schedule = const RecurringSchedulePolicy();

  final RecurringRuleRepository _rules;
  final LedgerRepository _ledger;
  final SaveRecurringRule _saveRule;
  final ListDueRecurringBills _listDue;
  final PostDueRecurringBills _postDue;
  final Clock _clock;
  final RecurringSchedulePolicy _schedule;

  @override
  ChatSkill get skill => ChatSkillCatalog.recurring;

  @override
  List<ChatToolPlugin> get tools => [
        _ListRecurringRulesTool(this),
        _ListDueRecurringTool(this),
        _SaveRecurringRuleTool(this),
        _PostRecurringTool(this),
        _SkipRecurringTool(this),
        _SetRecurringEnabledTool(this),
        _DeleteRecurringTool(this),
      ];
}

class _ListRecurringRulesTool implements ChatToolPlugin {
  _ListRecurringRulesTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_recurring_rules',
        title: '列出周期账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '列出当前周期账，包含规则 id、金额、周期、下次到期日和是否启用。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final rules = await _skill._rules.list();
    return ChatToolOutcome(
      content: jsonEncode({
        'count': rules.length,
        'rules': [for (final rule in rules) await _skill._ruleJson(rule)],
      }),
    );
  }
}

class _ListDueRecurringTool implements ChatToolPlugin {
  _ListDueRecurringTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_due_recurring',
        title: '列到期周期账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '列出已经到期、还没入账或跳过的周期账。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final due = await _skill._listDue.call();
    return ChatToolOutcome(
      content: jsonEncode({
        'count': due.length,
        'items': [
          for (final item in due)
            {
              ...await _skill._ruleJson(item.rule),
              'dueAt': item.dueAt.toIso8601String(),
            },
        ],
      }),
    );
  }
}

class _SaveRecurringRuleTool implements ChatToolPlugin {
  _SaveRecurringRuleTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'save_recurring_rule',
        title: '保存周期账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '新增或修改一条周期账。修改时传入已有规则 id。保存后立即写入，不需要再确认。',
        parameters: objectSchema(
          properties: {
            'id': stringProp('可选，修改已有周期账时传入规则 id'),
            'type': stringProp('expense / income / transfer，默认 expense'),
            'amountYuan': stringProp('金额，新增时必填'),
            'account': stringProp('支付方式名'),
            'counterAccount': stringProp('转账时的转入方式'),
            'category': stringProp('分类名'),
            'merchant': stringProp('商户或对方'),
            'note': stringProp('可选备注'),
            'frequency': stringProp('daily / weekly / monthly / yearly，默认 monthly'),
            'interval': {'type': 'integer', 'description': '间隔，默认 1，范围 1 到 30'},
            'startAt': stringProp('开始日期，格式 2026-12-28，默认今天'),
            'endAt': stringProp('可选结束日期'),
            'enabled': stringProp('是否启用，默认是'),
            'autoPost': stringProp('是否到期自动入账，默认否'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final existingId = parsed.string('id');
    final existing = existingId.isEmpty ? null : await _skill._rules.find(existingId);
    if (existingId.isNotEmpty && existing == null) {
      return const ChatToolOutcome(content: '周期账不存在');
    }
    final type = parsed.type() ?? existing?.type ?? TransactionType.expense;
    final amountYuan = parsed.string('amountYuan').isNotEmpty
        ? parsed.string('amountYuan')
        : existing == null
            ? ''
            : Money.fromFen(existing.amountFen).formatYuan(withSymbol: false);
    if (amountYuan.isEmpty) {
      return const ChatToolOutcome(content: '请提供周期账金额');
    }
    final accounts = await _skill._ledger.listAccounts();
    final categories = await _skill._ledger.listCategories();
    final account = matchAccountByName(accounts, parsed.string('account')) ??
        (existing == null ? null : accounts.where((item) => item.id == existing.accountId).firstOrNull);
    if (account == null) {
      return const ChatToolOutcome(content: '请选择支付方式');
    }
    final expectedType = type == TransactionType.income ? TransactionType.income : TransactionType.expense;
    final category = matchCategoryByName(categories, parsed.string('category'), type: expectedType) ??
        (existing == null
            ? null
            : categories.where((item) => item.id == existing.categoryId).firstOrNull);
    if (category == null) {
      return const ChatToolOutcome(content: '请选择分类');
    }
    String? counterAccountId = existing?.counterAccountId;
    if (type == TransactionType.transfer) {
      final counter = matchAccountByName(accounts, parsed.string('counterAccount'));
      if (counter == null && (counterAccountId == null || counterAccountId.isEmpty)) {
        return const ChatToolOutcome(content: '转账需要选择不同的转入方式');
      }
      if (counter != null) counterAccountId = counter.id;
    }
    final frequency = _frequency(parsed.string('frequency')) ?? existing?.frequency ?? RecurringFrequency.monthly;
    final startAt = parsed.time('startAt') ?? existing?.nextDueAt ?? _skill._clock.now();
    final saved = await _skill._saveRule.call(
      SaveRecurringRuleCommand(
        id: existing?.id,
        type: type,
        amountYuan: amountYuan,
        accountId: account.id,
        counterAccountId: counterAccountId,
        categoryId: category.id,
        merchant: parsed.string('merchant').isNotEmpty ? parsed.string('merchant') : (existing?.merchant ?? ''),
        note: parsed.string('note').isNotEmpty ? parsed.string('note') : (existing?.note ?? ''),
        frequency: frequency,
        interval: parsed.integer('interval') ?? existing?.interval ?? 1,
        startAt: startAt,
        endAt: parsed.time('endAt') ?? existing?.endAt,
        enabled: parsed.flag('enabled') ?? existing?.enabled ?? true,
        autoPost: parsed.flag('autoPost') ?? existing?.autoPost ?? false,
      ),
    );
    if (saved is Failure<RecurringRule>) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final rule = saved.requireValue;
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'rule': await _skill._ruleJson(rule),
        'message': existing == null ? '已新增周期账 ${rule.merchant}' : '已修改周期账 ${rule.merchant}',
      }),
    );
  }
}

class _PostRecurringTool implements ChatToolPlugin {
  _PostRecurringTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'post_recurring',
        title: '周期账入账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '把到期周期账记入账本。指定规则时会补记该规则所有已到期期数；传入 dueAt 时只入账那一期。不传规则则入账全部到期项。入账会立即写入。',
        parameters: objectSchema(
          properties: {
            'id': stringProp('可选，周期账规则 id'),
            'merchant': stringProp('可选，商户名，用于定位规则'),
            'dueAt': stringProp('可选，到期日，格式 2026-12-28'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    RecurringRule? rule;
    if (parsed.string('id').isNotEmpty || parsed.string('merchant').isNotEmpty) {
      final lookup = await _skill._lookupRule(parsed.string('id'), parsed.string('merchant'));
      if (lookup.error != null) {
        return ChatToolOutcome(content: lookup.error!);
      }
      rule = lookup.rule;
    }
    final posted = await _skill._postDue.call(
      ruleId: rule?.id,
      dueAt: parsed.time('dueAt'),
    );
    if (posted is Failure<int>) {
      return ChatToolOutcome(content: posted.failure.message);
    }
    return ChatToolOutcome(
      mutatedLedger: posted.requireValue > 0,
      content: jsonEncode({
        'ok': true,
        'posted': posted.requireValue,
        'message': posted.requireValue == 0 ? '没有需要入账的周期账' : '已入账 ${posted.requireValue} 笔周期账',
      }),
    );
  }
}

class _SkipRecurringTool implements ChatToolPlugin {
  _SkipRecurringTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'skip_recurring',
        title: '跳过周期账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '申请跳过当前到期的一期周期账。真正执行要等用户在聊天里确认。',
        parameters: objectSchema(
          properties: {
            'id': stringProp('周期账规则 id'),
            'merchant': stringProp('商户名，用于定位规则'),
            'dueAt': stringProp('可选，到期日，格式 2026-12-28'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final lookup = await _skill._lookupRule(parsed.string('id'), parsed.string('merchant'));
    if (lookup.error != null) {
      return ChatToolOutcome(content: lookup.error!);
    }
    final rule = lookup.rule!;
    if (!rule.enabled) {
      return const ChatToolOutcome(content: '周期账已停用');
    }
    final dueAt = parsed.time('dueAt') ?? rule.nextDueAt;
    final due = _skill._schedule.dateOnly(dueAt);
    if (_skill._schedule.dateOnly(rule.nextDueAt) != due) {
      return const ChatToolOutcome(content: '只能跳过当前到期的一期');
    }
    if (isAfterToday(_skill._schedule.occurredAt(due), _skill._clock.now())) {
      return const ChatToolOutcome(content: '还没到可跳过的日期');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.skipRecurring,
        title: '确认跳过这期周期账？',
        detail: '${rule.merchant} ${Money.fromFen(rule.amountFen).formatYuan()}',
        payload: {
          'id': rule.id,
          'dueAt': dueAt.toIso8601String(),
        },
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'message': '跳过周期账前需要用户确认，还没有跳过。',
      }),
    );
  }
}

class _SetRecurringEnabledTool implements ChatToolPlugin {
  _SetRecurringEnabledTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'set_recurring_enabled',
        title: '开关周期账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '启用或停用一条周期账。会立即写入。',
        parameters: objectSchema(
          required: ['enabled'],
          properties: {
            'id': stringProp('周期账规则 id'),
            'merchant': stringProp('商户名，用于定位规则'),
            'enabled': stringProp('true 启用，false 停用'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final enabled = parsed.flag('enabled');
    if (enabled == null) {
      return const ChatToolOutcome(content: '请说明要启用还是停用');
    }
    final lookup = await _skill._lookupRule(parsed.string('id'), parsed.string('merchant'));
    if (lookup.error != null) {
      return ChatToolOutcome(content: lookup.error!);
    }
    final rule = lookup.rule!;
    final saved = await _skill._saveRule.call(
      SaveRecurringRuleCommand(
        id: rule.id,
        type: rule.type,
        amountYuan: Money.fromFen(rule.amountFen).formatYuan(withSymbol: false),
        accountId: rule.accountId,
        counterAccountId: rule.counterAccountId,
        categoryId: rule.categoryId,
        merchant: rule.merchant,
        note: rule.note,
        frequency: rule.frequency,
        interval: rule.interval,
        startAt: rule.nextDueAt,
        endAt: rule.endAt,
        enabled: enabled,
        autoPost: rule.autoPost,
      ),
    );
    if (saved is Failure<RecurringRule>) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'enabled': enabled,
        'message': enabled ? '已启用周期账 ${rule.merchant}' : '已停用周期账 ${rule.merchant}',
      }),
    );
  }
}

class _DeleteRecurringTool implements ChatToolPlugin {
  _DeleteRecurringTool(this._skill);

  final RecurringSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'delete_recurring',
        title: '删除周期账',
        skillId: ChatSkillCatalog.recurring.id,
        description: '申请删除一条周期账。真正删除要等用户在聊天里确认。',
        parameters: objectSchema(
          properties: {
            'id': stringProp('周期账规则 id'),
            'merchant': stringProp('商户名，用于定位规则'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final lookup = await _skill._lookupRule(parsed.string('id'), parsed.string('merchant'));
    if (lookup.error != null) {
      return ChatToolOutcome(content: lookup.error!);
    }
    final rule = lookup.rule!;
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.deleteRecurring,
        title: '确认删除这条周期账？',
        detail: '${rule.merchant} ${Money.fromFen(rule.amountFen).formatYuan()}',
        payload: {'id': rule.id},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'message': '删除周期账前需要用户确认，还没有删。',
      }),
    );
  }
}

extension on RecurringSkill {
  Future<_RuleLookup> _lookupRule(String id, String merchant) async {
    if (id.trim().isNotEmpty) {
      final rule = await _rules.find(id.trim());
      if (rule == null) {
        return const _RuleLookup(error: '没有找到对应的周期账');
      }
      return _RuleLookup(rule: rule);
    }
    final text = merchant.trim();
    if (text.isEmpty) {
      return const _RuleLookup(error: '请指定周期账');
    }
    final rules = await _rules.list();
    final exact = [for (final rule in rules) if (rule.merchant == text) rule];
    if (exact.length == 1) return _RuleLookup(rule: exact.first);
    if (exact.length > 1) {
      return const _RuleLookup(error: '找到多条周期账，请说明更具体的商户或 id');
    }
    final fuzzy = [
      for (final rule in rules)
        if (rule.merchant.contains(text) || text.contains(rule.merchant)) rule,
    ];
    if (fuzzy.length == 1) return _RuleLookup(rule: fuzzy.first);
    if (fuzzy.length > 1) {
      return const _RuleLookup(error: '找到多条周期账，请说明更具体的商户或 id');
    }
    return const _RuleLookup(error: '没有找到对应的周期账');
  }

  Future<Map<String, dynamic>> _ruleJson(RecurringRule rule) async {
    final accounts = await _ledger.listAccounts();
    final categories = await _ledger.listCategories();
    String accountName(String? id) {
      if (id == null) return '';
      for (final account in accounts) {
        if (account.id == id) return account.name;
      }
      return id;
    }

    String categoryName(String id) {
      for (final category in categories) {
        if (category.id == id) return category.name;
      }
      return id;
    }

    return {
      'id': rule.id,
      'merchant': rule.merchant,
      'amount': Money.fromFen(rule.amountFen).formatYuan(),
      'type': rule.type.label,
      'account': accountName(rule.accountId),
      'counterAccount': accountName(rule.counterAccountId),
      'category': categoryName(rule.categoryId),
      'frequency': rule.frequency.label,
      'interval': rule.interval,
      'nextDueAt': rule.nextDueAt.toIso8601String(),
      'enabled': rule.enabled,
      'autoPost': rule.autoPost,
      'note': rule.note,
    };
  }
}

class _RuleLookup {
  const _RuleLookup({this.rule, this.error});

  final RecurringRule? rule;
  final String? error;
}

RecurringFrequency? _frequency(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'daily':
    case 'day':
    case '每天':
    case '每日':
      return RecurringFrequency.daily;
    case 'weekly':
    case 'week':
    case '每周':
      return RecurringFrequency.weekly;
    case 'monthly':
    case 'month':
    case '每月':
      return RecurringFrequency.monthly;
    case 'yearly':
    case 'year':
    case '每年':
      return RecurringFrequency.yearly;
    default:
      return null;
  }
}
