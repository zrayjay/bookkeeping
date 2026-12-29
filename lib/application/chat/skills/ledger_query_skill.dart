import 'dart:convert';

import '../../../domain/chat/entities/chat_action.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../ledger_chat_query.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class LedgerQuerySkill implements ChatSkillPlugin {
  LedgerQuerySkill(this._query);

  final LedgerChatQuery _query;

  @override
  ChatSkill get skill => ChatSkillCatalog.ledgerQuery;

  @override
  List<ChatToolPlugin> get tools => [
        _QueryLedgerTool(_query),
        _ListTransactionsTool(_query),
        _CompareLedgerTool(_query),
      ];
}

class _QueryLedgerTool implements ChatToolPlugin {
  _QueryLedgerTool(this._query);

  final LedgerChatQuery _query;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_ledger',
        title: '查询收支',
        skillId: ChatSkillCatalog.ledgerQuery.id,
        description: '按时间范围统计收入、支出、结余和分类花费。可按分类、商户、支付方式或金额区间筛选。数字由应用本地计算，不要自己估算。',
        parameters: objectSchema(
          properties: {
            'period': stringProp('today / month / year，默认 month'),
            'month': stringProp('可选，格式 2026-12'),
            'type': stringProp('expense / income / all'),
            'category': stringProp('可选分类名'),
            'merchant': stringProp('可选商户名'),
            'account': stringProp('可选支付方式名，如 微信 / 支付宝'),
            'amountYuan': stringProp('可选，精确金额'),
            'minYuan': stringProp('可选，最低金额，含该金额'),
            'maxYuan': stringProp('可选，最高金额，含该金额'),
            'overYuan': stringProp('可选，超过该金额，不含该金额'),
            'underYuan': stringProp('可选，低于该金额，不含该金额'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final spec = _spec(parsed);
    final bounds = _query.amountBounds(spec);
    if (bounds.error != null) {
      return ChatToolOutcome(content: bounds.error!);
    }
    final accountError = await _query.accountError(spec);
    if (accountError != null) {
      return ChatToolOutcome(content: accountError);
    }
    final result = await _query.run(spec);
    return ChatToolOutcome(
      query: result,
      content: jsonEncode({
        'title': result.title,
        'income': result.income.formatYuan(),
        'expense': result.expense.formatYuan(),
        'balance': result.balance.formatYuan(),
        'categories': [
          for (final item in result.categories.take(8))
            {'name': item.categoryName, 'amount': item.amount.formatYuan()},
        ],
        'transactions': [
          for (final tx in result.transactions)
            {
              'id': tx.id,
              'merchant': tx.merchant,
              'amount': tx.amount.formatYuan(),
              'type': tx.type.label,
              'occurredAt': tx.occurredAt.toIso8601String(),
            },
        ],
      }),
    );
  }
}

class _ListTransactionsTool implements ChatToolPlugin {
  _ListTransactionsTool(this._query);

  final LedgerChatQuery _query;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_transactions',
        title: '列出流水',
        skillId: ChatSkillCatalog.ledgerQuery.id,
        description: '列出符合条件的账单流水，包含账单 id，便于后续修改或删除。',
        parameters: objectSchema(
          properties: {
            'period': stringProp('today / month / year，默认 month'),
            'month': stringProp('可选，格式 2026-12'),
            'type': stringProp('expense / income / transfer / refund / all'),
            'category': stringProp('可选分类名'),
            'merchant': stringProp('可选商户名'),
            'account': stringProp('可选支付方式名，如 微信 / 支付宝'),
            'amountYuan': stringProp('可选，精确金额'),
            'minYuan': stringProp('可选，最低金额，含该金额'),
            'maxYuan': stringProp('可选，最高金额，含该金额'),
            'overYuan': stringProp('可选，超过该金额，不含该金额'),
            'underYuan': stringProp('可选，低于该金额，不含该金额'),
            'limit': {'type': 'integer', 'description': '最多返回条数，默认 12，最大 30'},
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final spec = _spec(parsed);
    final bounds = _query.amountBounds(spec);
    if (bounds.error != null) {
      return ChatToolOutcome(content: bounds.error!);
    }
    final accountError = await _query.accountError(spec);
    if (accountError != null) {
      return ChatToolOutcome(content: accountError);
    }
    final limit = (parsed.integer('limit') ?? 12).clamp(1, 30);
    final matched = await _query.match(spec);
    final result = await _query.run(spec, limit: limit);
    return ChatToolOutcome(
      query: result,
      content: jsonEncode({
        'count': matched.length,
        'transactions': [
          for (final tx in matched.take(limit))
            {
              'id': tx.id,
              'merchant': tx.merchant,
              'amount': tx.amount.formatYuan(),
              'type': tx.type.label,
              'occurredAt': tx.occurredAt.toIso8601String(),
              'note': tx.note,
            },
        ],
      }),
    );
  }
}

class _CompareLedgerTool implements ChatToolPlugin {
  _CompareLedgerTool(this._query);

  final LedgerChatQuery _query;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'compare_ledger',
        title: '对比收支',
        skillId: ChatSkillCatalog.ledgerQuery.id,
        description: '对比当前时期和上一时期的收入、支出。数字由应用本地计算。',
        parameters: objectSchema(
          properties: {
            'period': stringProp('today / month / year，默认 month。today 对比昨天，month 对比上月，year 对比去年'),
            'month': stringProp('可选，格式 2026-12'),
            'type': stringProp('expense / income / all'),
            'category': stringProp('可选分类名'),
            'merchant': stringProp('可选商户名'),
            'account': stringProp('可选支付方式名，如 微信 / 支付宝'),
            'amountYuan': stringProp('可选，精确金额'),
            'minYuan': stringProp('可选，最低金额，含该金额'),
            'maxYuan': stringProp('可选，最高金额，含该金额'),
            'overYuan': stringProp('可选，超过该金额，不含该金额'),
            'underYuan': stringProp('可选，低于该金额，不含该金额'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final spec = _spec(ChatToolArgs(args));
    final bounds = _query.amountBounds(spec);
    if (bounds.error != null) {
      return ChatToolOutcome(content: bounds.error!);
    }
    final accountError = await _query.accountError(spec);
    if (accountError != null) {
      return ChatToolOutcome(content: accountError);
    }
    final result = await _query.compare(spec);
    return ChatToolOutcome(
      compare: result,
      content: jsonEncode({
        'currentTitle': result.currentTitle,
        'previousTitle': result.previousTitle,
        'currentExpense': result.currentExpense.formatYuan(),
        'previousExpense': result.previousExpense.formatYuan(),
        'currentIncome': result.currentIncome.formatYuan(),
        'previousIncome': result.previousIncome.formatYuan(),
        'expenseDelta': result.expenseDelta.formatYuan(),
        'incomeDelta': result.incomeDelta.formatYuan(),
      }),
    );
  }
}

ChatQuerySpec _spec(ChatToolArgs args) {
  return ChatQuerySpec(
    period: args.period(),
    month: args.month(),
    type: args.type(allowAll: true),
    category: args.string('category'),
    merchant: args.string('merchant'),
    account: args.string('account'),
    amountYuan: args.string('amountYuan'),
    minYuan: args.string('minYuan'),
    maxYuan: args.string('maxYuan'),
    overYuan: args.string('overYuan'),
    underYuan: args.string('underYuan'),
  );
}
