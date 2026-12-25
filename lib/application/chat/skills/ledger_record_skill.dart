import 'dart:convert';

import '../../../core/time/clock.dart';
import '../../../core/time/local_time.dart';
import '../../../domain/chat/entities/chat_action.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/account.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../../domain/capture/services/categorizer.dart';
import '../../ledger/ledger_commands.dart';
import '../ledger_chat_query.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class LedgerRecordSkill implements ChatSkillPlugin {
  LedgerRecordSkill({
    required LedgerRepository repository,
    required AddManualEntry addManualEntry,
    required UpdateTransaction updateTransaction,
    required Clock clock,
    required LedgerChatQuery query,
  })  : _repository = repository,
        _addManualEntry = addManualEntry,
        _updateTransaction = updateTransaction,
        _clock = clock,
        _query = query,
        _categorizer = Categorizer(repository);

  final LedgerRepository _repository;
  final AddManualEntry _addManualEntry;
  final UpdateTransaction _updateTransaction;
  final Clock _clock;
  final LedgerChatQuery _query;
  final Categorizer _categorizer;

  @override
  ChatSkill get skill => ChatSkillCatalog.ledgerRecord;

  @override
  List<ChatToolPlugin> get tools => [
        _RecordEntryTool(this),
        _FindTransactionsTool(_query),
        _UpdateEntryTool(this),
        _DeleteEntryTool(this),
      ];
}

class _RecordEntryTool implements ChatToolPlugin {
  _RecordEntryTool(this._skill);

  final LedgerRecordSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'record_entry',
        title: '记一笔',
        skillId: ChatSkillCatalog.ledgerRecord.id,
        description: '写入一笔账单。金额必须明确。支付方式和分类尽量使用账本里已有的名称。',
        parameters: objectSchema(
          required: ['amountYuan'],
          properties: {
            'type': stringProp('expense / income / transfer / refund，默认 expense'),
            'amountYuan': stringProp('正数，最多两位小数'),
            'merchant': stringProp('商户或对方'),
            'category': stringProp('分类名'),
            'account': stringProp('支付方式名，如 微信 / 支付宝 / 现金 / 银行卡'),
            'counterAccount': stringProp('转账时的转入方式'),
            'occurredAt': stringProp('可选，ISO 日期或时间'),
            'note': stringProp('可选备注'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final amount = parsed.string('amountYuan');
    if (amount.isEmpty) {
      return const ChatToolOutcome(content: '金额不清楚，请先向用户确认金额。');
    }
    final accounts = await _skill._repository.listAccounts();
    final categories = await _skill._repository.listCategories();
    if (accounts.isEmpty) {
      return const ChatToolOutcome(content: '请先添加支付方式。');
    }
    final type = parsed.type() ?? TransactionType.expense;
    final account = _matchAccount(accounts, parsed.string('account')) ?? accounts.first;
    final counter = type == TransactionType.transfer
        ? _matchAccount(accounts, parsed.string('counterAccount'))
        : null;
    if (type == TransactionType.transfer && (counter == null || counter.id == account.id)) {
      return const ChatToolOutcome(content: '转账需要说明转出和转入方式。');
    }
    final categoryId = await _skill._categorizer.resolve(
      merchant: parsed.string('merchant'),
      type: type,
      categories: categories,
      categoryHint: parsed.string('category'),
    );
    var occurredAt = parsed.time('occurredAt') ?? _skill._clock.now();
    if (isAfterToday(occurredAt, _skill._clock.now())) {
      occurredAt = _skill._clock.now();
    }
    final saved = await _skill._addManualEntry.call(
      AddManualEntryCommand(
        type: type,
        amountYuan: amount,
        accountId: account.id,
        counterAccountId: counter?.id,
        categoryId: categoryId,
        merchant: parsed.string('merchant'),
        note: parsed.string('note').isEmpty ? '来自 AI 聊天' : parsed.string('note'),
        occurredAt: occurredAt,
      ),
    );
    return saved.fold(
      (tx) => ChatToolOutcome(
        recorded: tx,
        mutatedLedger: true,
        recordAction: ChatRecordAction.created,
        content: jsonEncode({
          'ok': true,
          'id': tx.id,
          'type': tx.type.label,
          'amount': tx.amount.formatYuan(),
          'merchant': tx.merchant,
        }),
      ),
      (failure) => ChatToolOutcome(content: failure.message),
    );
  }
}

class _FindTransactionsTool implements ChatToolPlugin {
  _FindTransactionsTool(this._query);

  final LedgerChatQuery _query;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'find_transactions',
        title: '查找账单',
        skillId: ChatSkillCatalog.ledgerRecord.id,
        description: '按商户、金额、分类或时间查找账单，返回 id。修改或删除前先调用这个工具。',
        parameters: objectSchema(
          properties: {
            'period': stringProp('today / month / year，默认 month'),
            'month': stringProp('可选，格式 2026-12'),
            'type': stringProp('expense / income / transfer / refund / all'),
            'category': stringProp('可选分类名'),
            'merchant': stringProp('可选商户名'),
            'amountYuan': stringProp('可选金额'),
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
    final spec = ChatQuerySpec(
      period: parsed.period(),
      month: parsed.month(),
      type: parsed.type(allowAll: true),
      category: parsed.string('category'),
      merchant: parsed.string('merchant'),
      amountYuan: parsed.string('amountYuan'),
      minYuan: parsed.string('minYuan'),
      maxYuan: parsed.string('maxYuan'),
      overYuan: parsed.string('overYuan'),
      underYuan: parsed.string('underYuan'),
    );
    final bounds = _query.amountBounds(spec);
    if (bounds.error != null) {
      return ChatToolOutcome(content: bounds.error!);
    }
    final matched = await _query.match(spec);
    return ChatToolOutcome(
      content: jsonEncode({
        'count': matched.length,
        'transactions': [
          for (final tx in matched.take(12))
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

class _UpdateEntryTool implements ChatToolPlugin {
  _UpdateEntryTool(this._skill);

  final LedgerRecordSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'update_entry',
        title: '修改账单',
        skillId: ChatSkillCatalog.ledgerRecord.id,
        description: '按账单 id 修改已入账记录。必须先查到唯一 id。',
        parameters: objectSchema(
          required: ['id'],
          properties: {
            'id': stringProp('账单 id'),
            'type': stringProp('expense / income / transfer / refund'),
            'amountYuan': stringProp('新金额'),
            'merchant': stringProp('新商户'),
            'category': stringProp('新分类名'),
            'account': stringProp('新支付方式名'),
            'counterAccount': stringProp('转账转入方式'),
            'occurredAt': stringProp('新时间'),
            'note': stringProp('新备注'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final existing = await _skill._repository.findTransaction(parsed.string('id'));
    if (existing == null) {
      return const ChatToolOutcome(content: '没有找到这笔账单，请先查找并确认 id。');
    }
    final accounts = await _skill._repository.listAccounts();
    final categories = await _skill._repository.listCategories();
    final type = parsed.type() ?? existing.type;
    final account = _matchAccount(accounts, parsed.string('account')) ??
        accounts.where((item) => item.id == existing.accountId).firstOrNull ??
        accounts.first;
    final counterName = parsed.string('counterAccount');
    final counter = type == TransactionType.transfer
        ? (_matchAccount(accounts, counterName) ??
            accounts.where((item) => item.id == existing.counterAccountId).firstOrNull)
        : null;
    final categoryId = parsed.string('category').isEmpty
        ? existing.categoryId
        : await _skill._categorizer.resolve(
            merchant: parsed.string('merchant').isEmpty ? existing.merchant : parsed.string('merchant'),
            type: type,
            categories: categories,
            categoryHint: parsed.string('category'),
          );
    var occurredAt = parsed.time('occurredAt') ?? existing.occurredAt;
    if (isAfterToday(occurredAt, _skill._clock.now())) {
      occurredAt = _skill._clock.now();
    }
    final saved = await _skill._updateTransaction.call(
      UpdateTransactionCommand(
        id: existing.id,
        type: type,
        amountYuan: parsed.string('amountYuan').isEmpty
            ? existing.amount.formatYuan(withSymbol: false)
            : parsed.string('amountYuan'),
        accountId: account.id,
        counterAccountId: counter?.id,
        categoryId: categoryId,
        merchant: parsed.string('merchant').isEmpty ? existing.merchant : parsed.string('merchant'),
        note: parsed.raw.containsKey('note') ? parsed.string('note') : existing.note,
        occurredAt: occurredAt,
      ),
    );
    return saved.fold(
      (tx) => ChatToolOutcome(
        recorded: tx,
        mutatedLedger: true,
        recordAction: ChatRecordAction.updated,
        content: jsonEncode({
          'ok': true,
          'id': tx.id,
          'amount': tx.amount.formatYuan(),
          'merchant': tx.merchant,
        }),
      ),
      (failure) => ChatToolOutcome(content: failure.message),
    );
  }
}

class _DeleteEntryTool implements ChatToolPlugin {
  _DeleteEntryTool(this._skill);

  final LedgerRecordSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'delete_entry',
        title: '删除账单',
        skillId: ChatSkillCatalog.ledgerRecord.id,
        description: '按账单 id 申请删除一笔记录。必须先查到唯一 id。真正删除要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['id'],
          properties: {
            'id': stringProp('账单 id'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final id = ChatToolArgs(args).string('id');
    final existing = await _skill._repository.findTransaction(id);
    if (existing == null) {
      return const ChatToolOutcome(content: '没有找到这笔账单，请先查找并确认 id。');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.deleteEntry,
        title: '确认删除这笔账单？',
        detail: '${existing.merchant} ${existing.amount.formatYuan()}',
        payload: {'id': existing.id},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'id': existing.id,
        'amount': existing.amount.formatYuan(),
        'merchant': existing.merchant,
        'message': '删除前需要用户确认，账单还没有删。',
      }),
    );
  }
}

Account? _matchAccount(List<Account> accounts, String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  for (final account in accounts) {
    if (account.name == text || account.id == text) return account;
  }
  for (final account in accounts) {
    if (text.contains(account.name) || account.name.contains(text)) return account;
  }
  return null;
}
