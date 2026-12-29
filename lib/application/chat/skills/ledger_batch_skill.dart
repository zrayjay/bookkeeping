import 'dart:convert';

import '../../../core/money/money.dart';
import '../../../core/result/result.dart';
import '../../../core/time/clock.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';
import '../../../domain/ledger/entities/transaction_query.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../ledger/search_transactions.dart';
import 'chat_name_match.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class LedgerBatchSkill implements ChatSkillPlugin {
  LedgerBatchSkill({
    required LedgerRepository repository,
    required SearchTransactions search,
    required Clock clock,
  })  : _repository = repository,
        _search = search,
        _clock = clock;

  final LedgerRepository _repository;
  final SearchTransactions _search;
  final Clock _clock;

  @override
  ChatSkill get skill => ChatSkillCatalog.ledgerBatch;

  @override
  List<ChatToolPlugin> get tools => [
        _SearchLedgerTool(this),
        _BatchRecategorizeTool(this),
        _BatchReaccountTool(this),
        _BatchDeleteTool(this),
      ];
}

class _SearchLedgerTool implements ChatToolPlugin {
  _SearchLedgerTool(this._skill);

  final LedgerBatchSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'search_ledger',
        title: '搜索账单',
        skillId: ChatSkillCatalog.ledgerBatch.id,
        description: '按关键词、时间、分类、支付方式或金额找出多笔账单，返回账单 id，便于后续批量整理。',
        parameters: objectSchema(properties: _searchFilterProperties),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final found = await _skill._searchItems(ChatToolArgs(args));
    if (found.error != null) {
      return ChatToolOutcome(content: found.error!);
    }
    return ChatToolOutcome(
      content: jsonEncode({
        'count': found.items.length,
        'income': found.income.formatYuan(),
        'expense': found.expense.formatYuan(),
        'transactions': [
          for (final tx in found.items.take(30)) _txJson(tx),
        ],
      }),
    );
  }
}

class _BatchRecategorizeTool implements ChatToolPlugin {
  _BatchRecategorizeTool(this._skill);

  final LedgerBatchSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'batch_recategorize',
        title: '批量改分类',
        skillId: ChatSkillCatalog.ledgerBatch.id,
        description: '申请把多笔账单改到同一个分类。category 是目标分类。可传账单 id，或用搜索条件定位。筛选当前分类请用 fromCategory。真正写入要等用户确认。收入和支出不能混改。',
        parameters: objectSchema(
          required: ['category'],
          properties: {
            ..._batchFilterProperties,
            'ids': stringProp('可选，账单 id，多个用逗号分隔'),
            'fromCategory': stringProp('可选，当前分类名，用于筛选'),
            'fromAccount': stringProp('可选，当前支付方式名，用于筛选'),
            'category': stringProp('目标分类名'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    if (parsed.string('category').isEmpty) {
      return const ChatToolOutcome(content: '请提供目标分类');
    }
    final resolved = await _skill._resolveTargets(
      parsed,
      categoryIsFilter: false,
    );
    if (resolved.error != null) {
      return ChatToolOutcome(content: resolved.error!);
    }
    final categories = await _skill._repository.listCategories();
    final category = matchCategoryByName(categories, parsed.string('category'));
    if (category == null) {
      return const ChatToolOutcome(content: '没有找到这个分类');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.batchRecategorize,
        title: '确认批量改分类？',
        detail: '将 ${resolved.items.length} 笔账单改到 ${category.name}',
        payload: {
          'ids': resolved.items.map((item) => item.id).join(','),
          'categoryId': category.id,
        },
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'count': resolved.items.length,
        'category': category.name,
        'message': '批量改分类前需要用户确认，账单还没有改。',
      }),
    );
  }
}

class _BatchReaccountTool implements ChatToolPlugin {
  _BatchReaccountTool(this._skill);

  final LedgerBatchSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'batch_reaccount',
        title: '批量改支付方式',
        skillId: ChatSkillCatalog.ledgerBatch.id,
        description: '申请把多笔账单改到同一个支付方式。account 是目标支付方式。筛选当前支付方式请用 fromAccount。转账不会被批量改。真正写入要等用户确认。',
        parameters: objectSchema(
          required: ['account'],
          properties: {
            ..._batchFilterProperties,
            'ids': stringProp('可选，账单 id，多个用逗号分隔'),
            'fromCategory': stringProp('可选，当前分类名，用于筛选'),
            'fromAccount': stringProp('可选，当前支付方式名，用于筛选'),
            'account': stringProp('目标支付方式名'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    if (parsed.string('account').isEmpty) {
      return const ChatToolOutcome(content: '请提供目标支付方式');
    }
    final resolved = await _skill._resolveTargets(
      parsed,
      accountIsFilter: false,
    );
    if (resolved.error != null) {
      return ChatToolOutcome(content: resolved.error!);
    }
    final accounts = await _skill._repository.listAccounts();
    final account = matchAccountByName(accounts, parsed.string('account'));
    if (account == null) {
      return const ChatToolOutcome(content: '没有找到这个支付方式');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.batchReaccount,
        title: '确认批量改支付方式？',
        detail: '将 ${resolved.items.length} 笔账单改到 ${account.name}',
        payload: {
          'ids': resolved.items.map((item) => item.id).join(','),
          'accountId': account.id,
        },
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'count': resolved.items.length,
        'account': account.name,
        'message': '批量改支付方式前需要用户确认，账单还没有改。',
      }),
    );
  }
}

class _BatchDeleteTool implements ChatToolPlugin {
  _BatchDeleteTool(this._skill);

  final LedgerBatchSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'batch_delete',
        title: '批量删除账单',
        skillId: ChatSkillCatalog.ledgerBatch.id,
        description: '申请删除多笔账单。可传账单 id，或用搜索条件定位。真正删除要等用户确认。',
        parameters: objectSchema(
          properties: {
            ..._searchFilterProperties,
            'ids': stringProp('可选，账单 id，多个用逗号分隔'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final resolved = await _skill._resolveTargets(ChatToolArgs(args));
    if (resolved.error != null) {
      return ChatToolOutcome(content: resolved.error!);
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.batchDelete,
        title: '确认批量删除账单？',
        detail: '将删除 ${resolved.items.length} 笔账单',
        payload: {'ids': resolved.items.map((item) => item.id).join(',')},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'count': resolved.items.length,
        'message': '批量删除前需要用户确认，账单还没有删。',
      }),
    );
  }
}

const _searchFilterProperties = {
  'keyword': {'type': 'string', 'description': '可选，商户或备注关键词'},
  'merchant': {'type': 'string', 'description': '可选，商户名，等同关键词'},
  'period': {'type': 'string', 'description': 'today / month / year / all，默认 month'},
  'month': {'type': 'string', 'description': '可选，格式 2026-12'},
  'type': {'type': 'string', 'description': 'expense / income / transfer / refund / all'},
  'category': {'type': 'string', 'description': '可选分类名'},
  'account': {'type': 'string', 'description': '可选支付方式名'},
  'minYuan': {'type': 'string', 'description': '可选，最低金额'},
  'maxYuan': {'type': 'string', 'description': '可选，最高金额'},
};

const _batchFilterProperties = {
  'keyword': {'type': 'string', 'description': '可选，商户或备注关键词'},
  'merchant': {'type': 'string', 'description': '可选，商户名，等同关键词'},
  'period': {'type': 'string', 'description': 'today / month / year / all，默认 month'},
  'month': {'type': 'string', 'description': '可选，格式 2026-12'},
  'type': {'type': 'string', 'description': 'expense / income / transfer / refund / all'},
  'minYuan': {'type': 'string', 'description': '可选，最低金额'},
  'maxYuan': {'type': 'string', 'description': '可选，最高金额'},
};

class _ResolvedTargets {
  const _ResolvedTargets({this.items = const [], this.error});

  final List<LedgerTransaction> items;
  final String? error;
}

class _SearchItems {
  const _SearchItems({
    this.items = const [],
    this.income = const Money.fromFen(0),
    this.expense = const Money.fromFen(0),
    this.error,
  });

  final List<LedgerTransaction> items;
  final Money income;
  final Money expense;
  final String? error;
}

extension on LedgerBatchSkill {
  Future<_ResolvedTargets> _resolveTargets(
    ChatToolArgs args, {
    bool categoryIsFilter = true,
    bool accountIsFilter = true,
  }) async {
    final ids = args.namesFor('ids');
    if (ids.isNotEmpty) {
      final items = <LedgerTransaction>[];
      for (final id in ids) {
        final tx = await _repository.findTransaction(id);
        if (tx != null) items.add(tx);
      }
      if (items.isEmpty) {
        return const _ResolvedTargets(error: '选中的账单已经不在了');
      }
      if (items.length > 50) {
        return const _ResolvedTargets(error: '一次最多整理 50 笔，请缩小范围');
      }
      return _ResolvedTargets(items: items);
    }
    if (!_hasScope(args, categoryIsFilter: categoryIsFilter, accountIsFilter: accountIsFilter)) {
      return const _ResolvedTargets(error: '请先指定要整理的账单，例如账单 id、商户、分类或支付方式');
    }
    final found = await _searchItems(
      args,
      categoryIsFilter: categoryIsFilter,
      accountIsFilter: accountIsFilter,
    );
    if (found.error != null) {
      return _ResolvedTargets(error: found.error);
    }
    if (found.items.isEmpty) {
      return const _ResolvedTargets(error: '没有找到符合条件的账单');
    }
    if (found.items.length > 50) {
      return _ResolvedTargets(error: '找到 ${found.items.length} 笔，一次最多整理 50 笔，请缩小范围');
    }
    return _ResolvedTargets(items: found.items);
  }

  bool _hasScope(
    ChatToolArgs args, {
    required bool categoryIsFilter,
    required bool accountIsFilter,
  }) {
    if (args.string('keyword').isNotEmpty || args.string('merchant').isNotEmpty) return true;
    if (args.string('fromCategory').isNotEmpty) return true;
    if (categoryIsFilter && args.string('category').isNotEmpty) return true;
    if (args.string('fromAccount').isNotEmpty) return true;
    if (accountIsFilter && args.string('account').isNotEmpty) return true;
    final typeText = args.string('type').toLowerCase();
    if (typeText.isNotEmpty && typeText != 'all' && typeText != '全部') return true;
    if (args.string('minYuan').isNotEmpty || args.string('maxYuan').isNotEmpty) return true;
    if (args.month() != null) return true;
    return false;
  }

  Future<_SearchItems> _searchItems(
    ChatToolArgs args, {
    bool categoryIsFilter = true,
    bool accountIsFilter = true,
  }) async {
    await _repository.ensureSeeded();
    final categories = await _repository.listCategories();
    final accounts = await _repository.listAccounts();
    final categoryName = args.string('fromCategory').isNotEmpty
        ? args.string('fromCategory')
        : (categoryIsFilter ? args.string('category') : '');
    String? categoryId;
    if (categoryName.isNotEmpty) {
      final category = matchCategoryByName(categories, categoryName);
      if (category == null) {
        return const _SearchItems(error: '没有找到这个分类');
      }
      categoryId = category.id;
    }
    final accountName = args.string('fromAccount').isNotEmpty
        ? args.string('fromAccount')
        : (accountIsFilter ? args.string('account') : '');
    String? accountId;
    if (accountName.isNotEmpty) {
      final account = matchAccountByName(accounts, accountName);
      if (account == null) {
        return const _SearchItems(error: '没有找到这个支付方式');
      }
      accountId = account.id;
    }
    final min = _fen(args.string('minYuan'));
    if (min.error != null) return _SearchItems(error: min.error);
    final max = _fen(args.string('maxYuan'));
    if (max.error != null) return _SearchItems(error: max.error);
    final period = args.string('period').toLowerCase();
    final month = args.month();
    final now = _clock.now();
    final TransactionTimeScope timeScope;
    DateTime? from;
    DateTime? to;
    if (month != null) {
      timeScope = TransactionTimeScope.month;
    } else if (period == 'all' || period == '全部') {
      timeScope = TransactionTimeScope.all;
    } else if (period == 'year' || period == '年' || period == '今年' || period == '本年') {
      timeScope = TransactionTimeScope.custom;
      from = DateTime(now.year, 1, 1);
      to = DateTime(now.year, now.month, now.day);
    } else if (period == 'today' || period == 'day' || period == '今天' || period == '今日') {
      timeScope = TransactionTimeScope.custom;
      from = DateTime(now.year, now.month, now.day);
      to = from;
    } else {
      timeScope = TransactionTimeScope.month;
    }
    final query = TransactionQuery(
      keyword: args.string('keyword').isNotEmpty ? args.string('keyword') : args.string('merchant'),
      timeScope: timeScope,
      month: month,
      from: from,
      to: to,
      type: args.type(allowAll: true),
      categoryId: categoryId,
      accountId: accountId,
      minFen: min.fen,
      maxFen: max.fen,
    );
    final result = await _search.call(query: query, now: _clock.now());
    if (result is Failure<TransactionQueryResult>) {
      return _SearchItems(error: result.failure.message);
    }
    return _SearchItems(
      items: result.requireValue.items,
      income: result.requireValue.income,
      expense: result.requireValue.expense,
    );
  }
}

({int? fen, String? error}) _fen(String raw) {
  if (raw.trim().isEmpty) return (fen: null, error: null);
  final parsed = Money.parseYuan(raw);
  if (parsed.isFailure) return (fen: null, error: parsed.failure.message);
  return (fen: parsed.requireValue.fen, error: null);
}

Map<String, dynamic> _txJson(LedgerTransaction tx) {
  return {
    'id': tx.id,
    'merchant': tx.merchant,
    'amount': tx.amount.formatYuan(),
    'type': tx.type.label,
    'occurredAt': tx.occurredAt.toIso8601String(),
    'note': tx.note,
  };
}
