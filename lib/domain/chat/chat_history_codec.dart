import 'dart:convert';

import '../../core/money/money.dart';
import '../capture/entities/capture_draft.dart';
import '../ledger/entities/account.dart';
import '../ledger/entities/ledger_enums.dart';
import '../ledger/entities/ledger_summary.dart';
import '../ledger/entities/ledger_transaction.dart';
import 'chat_history_limits.dart';
import 'entities/chat_message.dart';
import 'entities/chat_turn.dart';

class ChatHistoryCodec {
  static const maxMessages = ChatHistoryLimits.maxMessages;

  static List<ChatMessage> bound(
    List<ChatMessage> messages, {
    bool expirePending = false,
  }) {
    var kept = [
      for (final message in messages)
        if (message.role == ChatRole.user || message.role == ChatRole.assistant)
          compactMessage(message, expirePending: expirePending),
    ];
    if (kept.length > ChatHistoryLimits.maxMessages) {
      kept = kept.sublist(kept.length - ChatHistoryLimits.maxMessages);
    }
    while (kept.length > 1 && encodedBytes(kept) > ChatHistoryLimits.maxBytes) {
      kept = kept.sublist(1);
    }
    if (kept.length == 1 && encodedBytes(kept) > ChatHistoryLimits.maxBytes) {
      kept = [
        compactMessage(
          kept.single,
          expirePending: expirePending,
          aggressive: true,
        ),
      ];
    }
    return kept;
  }

  static List<ChatMessage> modelContext(List<ChatMessage> history) {
    var kept = [
      for (final message in history)
        if (message.role == ChatRole.user || message.role == ChatRole.assistant)
          compactMessage(message),
    ];
    if (kept.length > ChatHistoryLimits.modelContextMessages) {
      kept = kept.sublist(kept.length - ChatHistoryLimits.modelContextMessages);
    }
    while (kept.length > 1 &&
        _contextChars(kept) > ChatHistoryLimits.modelContextChars) {
      kept = kept.sublist(1);
    }
    return kept;
  }

  static ChatMessage compactMessage(
    ChatMessage message, {
    bool expirePending = false,
    bool aggressive = false,
  }) {
    final maxChars = aggressive ? 400 : ChatHistoryLimits.maxContentChars;
    return ChatMessage(
      role: message.role,
      content: clip(message.content, maxChars),
      turn: message.turn == null
          ? null
          : compactTurn(
              message.turn!,
              expirePending: expirePending,
              aggressive: aggressive,
            ),
    );
  }

  static ChatTurn compactTurn(
    ChatTurn turn, {
    bool expirePending = false,
    bool aggressive = false,
  }) {
    final query = turn.query;
    final draft = turn.draft;
    final assets = turn.assets;
    return ChatTurn(
      reply: clip(
        turn.reply,
        aggressive ? 400 : ChatHistoryLimits.maxContentChars,
      ),
      query: query == null
          ? null
          : ChatQueryResult(
              title: clip(query.title, 40),
              income: query.income,
              expense: query.expense,
              balance: query.balance,
              categories: query.categories
                  .take(ChatHistoryLimits.maxCategories)
                  .toList(),
              transactions: [
                for (final tx in query.transactions.take(
                  ChatHistoryLimits.maxTransactions,
                ))
                  _compactTx(tx),
              ],
            ),
      recorded: turn.recorded == null ? null : _compactTx(turn.recorded!),
      draft: draft == null
          ? null
          : CaptureDraft(
              id: draft.id,
              type: draft.type,
              amount: draft.amount,
              occurredAt: draft.occurredAt,
              accountId: draft.accountId,
              counterAccountId: draft.counterAccountId,
              categoryId: draft.categoryId,
              merchant: clip(draft.merchant, 40),
              note: clip(draft.note, 80),
              source: draft.source,
              fingerprint: '',
              rawText: clip(
                draft.rawText,
                ChatHistoryLimits.maxDraftRawTextChars,
              ),
              reason: clip(draft.reason, 80),
              status: draft.status,
              createdAt: draft.createdAt,
            ),
      assets: assets == null
          ? null
          : ChatAssetResult(
              total: assets.total,
              items: assets.items
                  .take(ChatHistoryLimits.maxAssetItems)
                  .toList(),
            ),
      budget: turn.budget,
      compare: turn.compare,
      analysis: turn.analysis == null
          ? null
          : ChatAnalysisResult(
              title: clip(turn.analysis!.title, 40),
              trend: turn.analysis!.trend.take(ChatHistoryLimits.maxTrendPoints).toList(),
              shares: turn.analysis!.shares.take(ChatHistoryLimits.maxShareItems).toList(),
              total: turn.analysis!.total,
            ),
      annualBill: turn.annualBill == null
          ? null
          : ChatAnnualBillResult(
              year: turn.annualBill!.year,
              income: turn.annualBill!.income,
              expense: turn.annualBill!.expense,
              balance: turn.annualBill!.balance,
              months: turn.annualBill!.months.take(ChatHistoryLimits.maxAnnualMonths).toList(),
            ),
      pending: expirePending ? null : turn.pending,
      usedTools: turn.usedTools.take(ChatHistoryLimits.maxUsedTools).toList(),
      mutatedLedger: turn.mutatedLedger,
      mutatedSettings: turn.mutatedSettings,
      recordAction: turn.recordAction,
    );
  }

  static List<Map<String, dynamic>> encode(List<ChatMessage> messages) {
    return [for (final message in bound(messages)) _encodeMessage(message)];
  }

  static List<ChatMessage> decode(Object? raw, {bool expirePending = false}) {
    if (raw is! List) return const [];
    return bound([
      for (final item in raw)
        if (item is Map)
          _decodeMessage(
            item.map((key, value) => MapEntry(key.toString(), value)),
          ),
    ], expirePending: expirePending);
  }

  static int encodedBytes(List<ChatMessage> messages) {
    return utf8
        .encode(
          jsonEncode([for (final message in messages) _encodeMessage(message)]),
        )
        .length;
  }

  static String clip(String text, int maxChars) {
    final trimmed = text.trim();
    if (trimmed.length <= maxChars) return trimmed;
    return '${trimmed.substring(0, maxChars)}…';
  }

  static int _contextChars(List<ChatMessage> messages) {
    var total = 0;
    for (final message in messages) {
      total += message.content.length;
      final turn = message.turn;
      if (turn == null) continue;
      total += turn.reply.length;
      if (turn.query != null) total += 80;
      if (turn.recorded != null) total += 40;
    }
    return total;
  }

  static LedgerTransaction _compactTx(LedgerTransaction tx) {
    return LedgerTransaction(
      id: tx.id,
      type: tx.type,
      amount: tx.amount,
      occurredAt: tx.occurredAt,
      accountId: tx.accountId,
      counterAccountId: tx.counterAccountId,
      categoryId: tx.categoryId,
      merchant: clip(tx.merchant, 40),
      note: clip(tx.note, 80),
      source: tx.source,
      fingerprint: '',
      createdAt: tx.createdAt,
      updatedAt: tx.updatedAt,
    );
  }

  static Map<String, dynamic> _encodeMessage(ChatMessage message) {
    return {
      'role': message.role.name,
      'content': message.content,
      if (message.turn != null) 'turn': _encodeTurn(message.turn!),
    };
  }

  static ChatMessage _decodeMessage(Map<String, dynamic> json) {
    return ChatMessage(
      role: _role(json['role']?.toString() ?? ''),
      content: json['content']?.toString() ?? '',
      turn: json['turn'] is Map
          ? _decodeTurn(
              (json['turn'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
    );
  }

  static Map<String, dynamic> _encodeTurn(ChatTurn turn) {
    return {
      'reply': turn.reply,
      'usedTools': turn.usedTools,
      'mutatedLedger': turn.mutatedLedger,
      'mutatedSettings': turn.mutatedSettings,
      if (turn.recordAction != null) 'recordAction': turn.recordAction!.name,
      if (turn.query != null) 'query': _encodeQuery(turn.query!),
      if (turn.recorded != null) 'recorded': _encodeTx(turn.recorded!),
      if (turn.draft != null) 'draft': _encodeDraft(turn.draft!),
      if (turn.assets != null) 'assets': _encodeAssets(turn.assets!),
      if (turn.budget != null) 'budget': _encodeBudget(turn.budget!),
      if (turn.compare != null) 'compare': _encodeCompare(turn.compare!),
      if (turn.analysis != null) 'analysis': _encodeAnalysis(turn.analysis!),
      if (turn.annualBill != null) 'annualBill': _encodeAnnualBill(turn.annualBill!),
      if (turn.pending != null) 'pending': _encodePending(turn.pending!),
    };
  }

  static ChatTurn _decodeTurn(Map<String, dynamic> json) {
    return ChatTurn(
      reply: json['reply']?.toString() ?? '',
      usedTools: [
        for (final item in (json['usedTools'] as List? ?? const []))
          item.toString(),
      ],
      mutatedLedger: json['mutatedLedger'] == true,
      mutatedSettings: json['mutatedSettings'] == true,
      recordAction: _recordAction(json['recordAction']?.toString()),
      query: json['query'] is Map
          ? _decodeQuery(
              (json['query'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      recorded: json['recorded'] is Map
          ? _decodeTx(
              (json['recorded'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      draft: json['draft'] is Map
          ? _decodeDraft(
              (json['draft'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      assets: json['assets'] is Map
          ? _decodeAssets(
              (json['assets'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      budget: json['budget'] is Map
          ? _decodeBudget(
              (json['budget'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      compare: json['compare'] is Map
          ? _decodeCompare(
              (json['compare'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      analysis: json['analysis'] is Map
          ? _decodeAnalysis(
              (json['analysis'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      annualBill: json['annualBill'] is Map
          ? _decodeAnnualBill(
              (json['annualBill'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      pending: json['pending'] is Map
          ? _decodePending(
              (json['pending'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
    );
  }

  static Map<String, dynamic> _encodeQuery(ChatQueryResult query) {
    return {
      'title': query.title,
      'incomeFen': query.income.fen,
      'expenseFen': query.expense.fen,
      'balanceFen': query.balance.fen,
      'categories': [
        for (final item in query.categories)
          {
            'categoryId': item.categoryId,
            'categoryName': item.categoryName,
            'amountFen': item.amount.fen,
          },
      ],
      'transactions': [for (final tx in query.transactions) _encodeTx(tx)],
    };
  }

  static ChatQueryResult _decodeQuery(Map<String, dynamic> json) {
    return ChatQueryResult(
      title: json['title']?.toString() ?? '',
      income: Money.fromFen(_int(json['incomeFen'])),
      expense: Money.fromFen(_int(json['expenseFen'])),
      balance: Money.fromFen(_int(json['balanceFen'])),
      categories: [
        for (final item in (json['categories'] as List? ?? const []))
          if (item is Map)
            CategorySpend(
              categoryId: item['categoryId']?.toString() ?? '',
              categoryName: item['categoryName']?.toString() ?? '',
              amount: Money.fromFen(_int(item['amountFen'])),
            ),
      ],
      transactions: [
        for (final item in (json['transactions'] as List? ?? const []))
          if (item is Map)
            _decodeTx(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ),
      ],
    );
  }

  static Map<String, dynamic> _encodeTx(LedgerTransaction tx) {
    return {
      'id': tx.id,
      'type': tx.type.name,
      'amountFen': tx.amount.fen,
      'occurredAt': tx.occurredAt.toIso8601String(),
      'accountId': tx.accountId,
      'counterAccountId': tx.counterAccountId,
      'categoryId': tx.categoryId,
      'merchant': tx.merchant,
      'note': tx.note,
      'source': tx.source.name,
      'fingerprint': tx.fingerprint,
      'createdAt': tx.createdAt.toIso8601String(),
      'updatedAt': tx.updatedAt.toIso8601String(),
    };
  }

  static LedgerTransaction _decodeTx(Map<String, dynamic> json) {
    return LedgerTransaction(
      id: json['id']?.toString() ?? '',
      type: _txType(json['type']?.toString()),
      amount: Money.fromFen(_int(json['amountFen'])),
      occurredAt:
          DateTime.tryParse(json['occurredAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      accountId: json['accountId']?.toString() ?? '',
      counterAccountId: json['counterAccountId']?.toString(),
      categoryId: json['categoryId']?.toString() ?? '',
      merchant: json['merchant']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      source: _source(json['source']?.toString()),
      fingerprint: json['fingerprint']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  static Map<String, dynamic> _encodeDraft(CaptureDraft draft) {
    return {
      'id': draft.id,
      'type': draft.type.name,
      'amountFen': draft.amount.fen,
      'occurredAt': draft.occurredAt.toIso8601String(),
      'accountId': draft.accountId,
      'counterAccountId': draft.counterAccountId,
      'categoryId': draft.categoryId,
      'merchant': draft.merchant,
      'note': draft.note,
      'source': draft.source.name,
      'fingerprint': draft.fingerprint,
      'rawText': draft.rawText,
      'reason': draft.reason,
      'status': draft.status.name,
      'createdAt': draft.createdAt.toIso8601String(),
    };
  }

  static CaptureDraft _decodeDraft(Map<String, dynamic> json) {
    return CaptureDraft(
      id: json['id']?.toString() ?? '',
      type: _txType(json['type']?.toString()),
      amount: Money.fromFen(_int(json['amountFen'])),
      occurredAt:
          DateTime.tryParse(json['occurredAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      accountId: json['accountId']?.toString() ?? '',
      counterAccountId: json['counterAccountId']?.toString(),
      categoryId: json['categoryId']?.toString() ?? '',
      merchant: json['merchant']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      source: _source(json['source']?.toString()),
      fingerprint: json['fingerprint']?.toString() ?? '',
      rawText: json['rawText']?.toString() ?? '',
      reason: json['reason']?.toString() ?? '',
      status: _draftStatus(json['status']?.toString()),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  static Map<String, dynamic> _encodeAssets(ChatAssetResult assets) {
    return {
      'totalFen': assets.total.fen,
      'items': [
        for (final item in assets.items)
          {
            'id': item.account.id,
            'name': item.account.name,
            'sortOrder': item.account.sortOrder,
            'iconKey': item.account.iconKey,
            'balanceFen': item.balance.fen,
          },
      ],
    };
  }

  static ChatAssetResult _decodeAssets(Map<String, dynamic> json) {
    return ChatAssetResult(
      total: Money.fromFen(_int(json['totalFen'])),
      items: [
        for (final item in (json['items'] as List? ?? const []))
          if (item is Map)
            ChatAssetItem(
              account: Account(
                id: item['id']?.toString() ?? '',
                name: item['name']?.toString() ?? '',
                sortOrder: _int(item['sortOrder']),
                iconKey: item['iconKey']?.toString() ?? '',
              ),
              balance: Money.fromFen(_int(item['balanceFen'])),
            ),
      ],
    );
  }

  static Map<String, dynamic> _encodeBudget(ChatBudgetResult budget) {
    return {
      'budgetFen': budget.budget.fen,
      'spentFen': budget.spent.fen,
      'remainingFen': budget.remaining.fen,
    };
  }

  static ChatBudgetResult _decodeBudget(Map<String, dynamic> json) {
    return ChatBudgetResult(
      budget: Money.fromFen(_int(json['budgetFen'])),
      spent: Money.fromFen(_int(json['spentFen'])),
      remaining: Money.fromFen(_int(json['remainingFen'])),
    );
  }

  static Map<String, dynamic> _encodeCompare(ChatCompareResult compare) {
    return {
      'currentTitle': compare.currentTitle,
      'previousTitle': compare.previousTitle,
      'currentExpenseFen': compare.currentExpense.fen,
      'previousExpenseFen': compare.previousExpense.fen,
      'currentIncomeFen': compare.currentIncome.fen,
      'previousIncomeFen': compare.previousIncome.fen,
      'expenseDeltaFen': compare.expenseDelta.fen,
      'incomeDeltaFen': compare.incomeDelta.fen,
    };
  }

  static ChatCompareResult _decodeCompare(Map<String, dynamic> json) {
    return ChatCompareResult(
      currentTitle: json['currentTitle']?.toString() ?? '',
      previousTitle: json['previousTitle']?.toString() ?? '',
      currentExpense: Money.fromFen(_int(json['currentExpenseFen'])),
      previousExpense: Money.fromFen(_int(json['previousExpenseFen'])),
      currentIncome: Money.fromFen(_int(json['currentIncomeFen'])),
      previousIncome: Money.fromFen(_int(json['previousIncomeFen'])),
      expenseDelta: Money.fromFen(_int(json['expenseDeltaFen'])),
      incomeDelta: Money.fromFen(_int(json['incomeDeltaFen'])),
    );
  }

  static Map<String, dynamic> _encodeAnalysis(ChatAnalysisResult analysis) {
    return {
      'title': analysis.title,
      'totalFen': analysis.total.fen,
      'trend': [
        for (final point in analysis.trend)
          {
            'label': point.label,
            'incomeFen': point.income.fen,
            'expenseFen': point.expense.fen,
          },
      ],
      'shares': [
        for (final item in analysis.shares)
          {
            'categoryName': item.categoryName,
            'amountFen': item.amount.fen,
            'percent': item.percent,
          },
      ],
    };
  }

  static ChatAnalysisResult _decodeAnalysis(Map<String, dynamic> json) {
    return ChatAnalysisResult(
      title: json['title']?.toString() ?? '',
      total: Money.fromFen(_int(json['totalFen'])),
      trend: [
        for (final item in (json['trend'] as List? ?? const []))
          if (item is Map)
            ChatTrendPoint(
              label: item['label']?.toString() ?? '',
              income: Money.fromFen(_int(item['incomeFen'])),
              expense: Money.fromFen(_int(item['expenseFen'])),
            ),
      ],
      shares: [
        for (final item in (json['shares'] as List? ?? const []))
          if (item is Map)
            ChatShareItem(
              categoryName: item['categoryName']?.toString() ?? '',
              amount: Money.fromFen(_int(item['amountFen'])),
              percent: item['percent']?.toString() ?? '',
            ),
      ],
    );
  }

  static Map<String, dynamic> _encodeAnnualBill(ChatAnnualBillResult bill) {
    return {
      'year': bill.year,
      'incomeFen': bill.income.fen,
      'expenseFen': bill.expense.fen,
      'balanceFen': bill.balance.fen,
      'months': [
        for (final item in bill.months)
          {
            'month': item.month,
            'incomeFen': item.income.fen,
            'expenseFen': item.expense.fen,
            'balanceFen': item.balance.fen,
          },
      ],
    };
  }

  static ChatAnnualBillResult _decodeAnnualBill(Map<String, dynamic> json) {
    return ChatAnnualBillResult(
      year: _int(json['year']),
      income: Money.fromFen(_int(json['incomeFen'])),
      expense: Money.fromFen(_int(json['expenseFen'])),
      balance: Money.fromFen(_int(json['balanceFen'])),
      months: [
        for (final item in (json['months'] as List? ?? const []))
          if (item is Map)
            ChatAnnualMonth(
              month: _int(item['month']),
              income: Money.fromFen(_int(item['incomeFen'])),
              expense: Money.fromFen(_int(item['expenseFen'])),
              balance: Money.fromFen(_int(item['balanceFen'])),
            ),
      ],
    );
  }

  static Map<String, dynamic> _encodePending(ChatPendingAction pending) {
    return {
      'kind': pending.kind.name,
      'title': pending.title,
      'detail': pending.detail,
      'payload': pending.payload,
    };
  }

  static ChatPendingAction? _decodePending(Map<String, dynamic> json) {
    final kind = _pendingKind(json['kind']?.toString());
    if (kind == null) return null;
    final payload = json['payload'];
    return ChatPendingAction(
      kind: kind,
      title: json['title']?.toString() ?? '',
      detail: json['detail']?.toString() ?? '',
      payload: payload is Map
          ? payload.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const {},
    );
  }

  static ChatRole _role(String raw) {
    return ChatRole.values.where((item) => item.name == raw).firstOrNull ??
        ChatRole.assistant;
  }

  static ChatRecordAction? _recordAction(String? raw) {
    return ChatRecordAction.values
        .where((item) => item.name == raw)
        .firstOrNull;
  }

  static ChatPendingKind? _pendingKind(String? raw) {
    return ChatPendingKind.values.where((item) => item.name == raw).firstOrNull;
  }

  static TransactionType _txType(String? raw) {
    return TransactionType.values
            .where((item) => item.name == raw)
            .firstOrNull ??
        TransactionType.expense;
  }

  static EntrySource _source(String? raw) {
    return EntrySource.values.where((item) => item.name == raw).firstOrNull ??
        EntrySource.manual;
  }

  static DraftStatus _draftStatus(String? raw) {
    return DraftStatus.values.where((item) => item.name == raw).firstOrNull ??
        DraftStatus.pending;
  }

  static int _int(Object? value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
