import '../../core/money/money.dart';
import '../../core/time/clock.dart';
import '../../domain/chat/entities/chat_action.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';

class LedgerChatQuery {
  LedgerChatQuery(this._repository, this._clock);

  final LedgerRepository _repository;
  final Clock _clock;

  Future<ChatQueryResult> run(ChatQuerySpec spec, {int limit = 8}) async {
    final bounds = amountBounds(spec);
    if (bounds.error != null) {
      throw ArgumentError(bounds.error);
    }
    final matched = await match(spec);
    final categories = await _repository.listCategories();
    final categoryNames = {for (final item in categories) item.id: item.name};
    var expenseFen = 0;
    var incomeFen = 0;
    final spendByCategory = <String, int>{};
    for (final tx in matched) {
      expenseFen += expenseContribution(tx);
      incomeFen += incomeContribution(tx);
      final signed = expenseContribution(tx);
      if (signed != 0) {
        spendByCategory[tx.categoryId] = (spendByCategory[tx.categoryId] ?? 0) + signed;
      }
    }
    final categorySpend = spendByCategory.entries
        .map(
          (entry) => CategorySpend(
            categoryId: entry.key,
            categoryName: categoryNames[entry.key] ?? '未分类',
            amount: Money.fromFen(entry.value),
          ),
        )
        .where((item) => item.amount.fen > 0)
        .toList()
      ..sort((a, b) => b.amount.fen.compareTo(a.amount.fen));
    final range = rangeFor(spec, _clock.now());
    return ChatQueryResult(
      title: queryTitle(spec, range.$1),
      income: Money.fromFen(incomeFen),
      expense: Money.fromFen(expenseFen),
      balance: Money.fromFen(incomeFen - expenseFen),
      categories: categorySpend,
      transactions: matched.take(limit).toList(),
    );
  }

  Future<String?> accountError(ChatQuerySpec spec) async {
    if (spec.account.trim().isEmpty) return null;
    final ids = await _accountIdsFor(spec.account);
    if (ids.isEmpty) return '没有找到支付方式 ${spec.account}';
    return null;
  }

  Future<List<LedgerTransaction>> match(ChatQuerySpec spec, {String amountYuan = ''}) async {
    return _matchInRange(spec, rangeFor(spec, _clock.now()), amountYuan: amountYuan);
  }

  Future<List<LedgerTransaction>> _matchInRange(
    ChatQuerySpec spec,
    (DateTime, DateTime) range, {
    String amountYuan = '',
  }) async {
    final transactions = await _repository.listTransactions();
    final categories = await _repository.listCategories();
    final categoryNames = {for (final item in categories) item.id: item.name};
    final accountIds = await _accountIdsFor(spec.account);
    if (spec.account.isNotEmpty && accountIds.isEmpty) {
      return const [];
    }
    final bounds = amountBounds(spec, amountYuan: amountYuan);
    if (bounds.error != null) {
      return const [];
    }
    bool inScope(LedgerTransaction tx) {
      if (tx.occurredAt.isBefore(range.$1) || !tx.occurredAt.isBefore(range.$2)) {
        return false;
      }
      if (spec.type != null && tx.type != spec.type) {
        final allowLinkedRefund = bounds.hasFilter &&
            spec.type == TransactionType.expense &&
            tx.type == TransactionType.refund;
        if (!allowLinkedRefund) return false;
      }
      if (spec.category.isNotEmpty) {
        final name = categoryNames[tx.categoryId] ?? '';
        if (!name.contains(spec.category) && !spec.category.contains(name)) {
          return false;
        }
      }
      if (spec.merchant.isNotEmpty && !tx.merchant.contains(spec.merchant)) {
        return false;
      }
      if (accountIds.isNotEmpty &&
          !accountIds.contains(tx.accountId) &&
          (tx.counterAccountId == null || !accountIds.contains(tx.counterAccountId))) {
        return false;
      }
      return true;
    }

    final scoped = [for (final tx in transactions) if (inScope(tx)) tx];
    final matched = [
      for (final tx in scoped)
        if (bounds.matches(tx.amount.fen) &&
            !(spec.type == TransactionType.expense && tx.type == TransactionType.refund))
          tx,
    ];
    if (bounds.hasFilter && (spec.type == null || spec.type == TransactionType.expense)) {
      final matchedExpenseCategories = {
        for (final tx in matched)
          if (tx.type == TransactionType.expense) tx.categoryId,
      };
      final matchedExpenseMerchants = {
        for (final tx in matched)
          if (tx.type == TransactionType.expense) tx.merchant,
      };
      for (final tx in scoped) {
        if (tx.type != TransactionType.refund) continue;
        if (matched.any((item) => item.id == tx.id)) continue;
        final linked = spec.merchant.isNotEmpty
            ? matchedExpenseMerchants.contains(tx.merchant)
            : matchedExpenseCategories.contains(tx.categoryId);
        if (linked) matched.add(tx);
      }
    }
    matched.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return matched;
  }

  ChatAmountBounds amountBounds(ChatQuerySpec spec, {String amountYuan = ''}) {
    final exactRaw = amountYuan.trim().isNotEmpty ? amountYuan : spec.amountYuan;
    final exact = _parseBound(exactRaw);
    if (exact.error != null) return ChatAmountBounds(error: exact.error);
    final min = _parseBound(spec.minYuan);
    if (min.error != null) return ChatAmountBounds(error: min.error);
    final max = _parseBound(spec.maxYuan);
    if (max.error != null) return ChatAmountBounds(error: max.error);
    final over = _parseBound(spec.overYuan);
    if (over.error != null) return ChatAmountBounds(error: over.error);
    final under = _parseBound(spec.underYuan);
    if (under.error != null) return ChatAmountBounds(error: under.error);
    if (min.fen != null && max.fen != null && min.fen! > max.fen!) {
      return const ChatAmountBounds(error: '最低金额不能高于最高金额');
    }
    if (over.fen != null && under.fen != null && over.fen! >= under.fen!) {
      return const ChatAmountBounds(error: '金额区间无效');
    }
    if (min.fen != null && under.fen != null && min.fen! >= under.fen!) {
      return const ChatAmountBounds(error: '金额区间无效');
    }
    if (max.fen != null && over.fen != null && max.fen! <= over.fen!) {
      return const ChatAmountBounds(error: '金额区间无效');
    }
    if (exact.fen != null) {
      final probe = ChatAmountBounds(
        minFen: min.fen,
        maxFen: max.fen,
        overFen: over.fen,
        underFen: under.fen,
      );
      if (!probe.matches(exact.fen!)) {
        return const ChatAmountBounds(error: '精确金额不在给定区间内');
      }
    }
    return ChatAmountBounds(
      exactFen: exact.fen,
      minFen: min.fen,
      maxFen: max.fen,
      overFen: over.fen,
      underFen: under.fen,
    );
  }

  (DateTime, DateTime) rangeFor(ChatQuerySpec spec, DateTime now) {
    switch (spec.period) {
      case ChatQueryPeriod.today:
        final start = DateTime(now.year, now.month, now.day);
        return (start, start.add(const Duration(days: 1)));
      case ChatQueryPeriod.year:
        final year = spec.month?.year ?? now.year;
        return (DateTime(year), DateTime(year + 1));
      case ChatQueryPeriod.month:
        final month = spec.month ?? DateTime(now.year, now.month);
        return (DateTime(month.year, month.month), DateTime(month.year, month.month + 1));
    }
  }

  Future<ChatCompareResult> compare(ChatQuerySpec spec) async {
    final bounds = amountBounds(spec);
    if (bounds.error != null) {
      throw ArgumentError(bounds.error);
    }
    final now = _clock.now();
    final currentRange = rangeFor(spec, now);
    final previousRange = previousRangeFor(spec, now);
    final current = await _totalsIn(spec, currentRange);
    final previous = await _totalsIn(spec, previousRange);
    return ChatCompareResult(
      currentTitle: spec.period == ChatQueryPeriod.today
          ? '今日${_amountTitle(spec)}收支'
          : queryTitle(spec, currentRange.$1),
      previousTitle: spec.period == ChatQueryPeriod.today
          ? '昨日${_amountTitle(spec)}收支'
          : queryTitle(spec, previousRange.$1),
      currentExpense: current.expense,
      previousExpense: previous.expense,
      currentIncome: current.income,
      previousIncome: previous.income,
      expenseDelta: current.expense - previous.expense,
      incomeDelta: current.income - previous.income,
    );
  }

  (DateTime, DateTime) previousRangeFor(ChatQuerySpec spec, DateTime now) {
    final current = rangeFor(spec, now);
    switch (spec.period) {
      case ChatQueryPeriod.today:
        return (current.$1.subtract(const Duration(days: 1)), current.$1);
      case ChatQueryPeriod.year:
        return (DateTime(current.$1.year - 1), current.$1);
      case ChatQueryPeriod.month:
        final start = current.$1;
        return (DateTime(start.year, start.month - 1), start);
    }
  }

  Future<({Money income, Money expense})> _totalsIn(
    ChatQuerySpec spec,
    (DateTime, DateTime) range,
  ) async {
    final matched = await _matchInRange(spec, range);
    var expenseFen = 0;
    var incomeFen = 0;
    for (final tx in matched) {
      expenseFen += expenseContribution(tx);
      incomeFen += incomeContribution(tx);
    }
    return (income: Money.fromFen(incomeFen), expense: Money.fromFen(expenseFen));
  }

  String queryTitle(ChatQuerySpec spec, DateTime start) {
    final scope = switch (spec.period) {
      ChatQueryPeriod.today => '今日',
      ChatQueryPeriod.year => '${start.year}年',
      ChatQueryPeriod.month => '${start.year}年${start.month}月',
    };
    final category = spec.category.isEmpty ? '' : spec.category;
    final merchant = spec.merchant.isEmpty ? '' : spec.merchant;
    final account = spec.account.isEmpty ? '' : spec.account;
    final amount = _amountTitle(spec);
    return '$scope$account$category$merchant$amount收支';
  }

  String _amountTitle(ChatQuerySpec spec) {
    final exact = _displayAmount(spec.amountYuan);
    final min = _displayAmount(spec.minYuan);
    final max = _displayAmount(spec.maxYuan);
    final over = _displayAmount(spec.overYuan);
    final under = _displayAmount(spec.underYuan);
    final parts = <String>[
      if (exact.isNotEmpty) '金额$exact元',
      if (min.isNotEmpty) '$min元及以上',
      if (max.isNotEmpty) '$max元及以下',
      if (over.isNotEmpty) '超过$over元',
      if (under.isNotEmpty) '低于$under元',
    ];
    return parts.isEmpty ? '' : parts.join();
  }

  String _displayAmount(String raw) {
    return raw
        .trim()
        .replaceAll('人民币', '')
        .replaceAll('块钱', '')
        .replaceAll('块', '')
        .replaceAll('元', '')
        .trim();
  }

  Future<Set<String>> _accountIdsFor(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return {};
    final accounts = await _repository.listAccounts();
    return {
      for (final account in accounts)
        if (account.id == text || account.name == text || account.name.contains(text) || text.contains(account.name))
          account.id,
    };
  }

  int expenseContribution(LedgerTransaction tx) {
    switch (tx.type) {
      case TransactionType.expense:
        return tx.amount.fen;
      case TransactionType.refund:
        return -tx.amount.fen;
      case TransactionType.income:
      case TransactionType.transfer:
        return 0;
    }
  }

  int incomeContribution(LedgerTransaction tx) {
    switch (tx.type) {
      case TransactionType.income:
        return tx.amount.fen;
      case TransactionType.expense:
      case TransactionType.refund:
      case TransactionType.transfer:
        return 0;
    }
  }

  ({int? fen, String? error}) _parseBound(String raw) {
    final text = _displayAmount(raw);
    if (text.isEmpty) return (fen: null, error: null);
    final parsed = Money.parseYuan(text);
    if (parsed.isFailure) {
      return (fen: null, error: parsed.failure.message);
    }
    if (parsed.requireValue.fen < 0) {
      return (fen: null, error: '金额不能为负数');
    }
    return (fen: parsed.requireValue.fen, error: null);
  }
}

class ChatAmountBounds {
  const ChatAmountBounds({
    this.exactFen,
    this.minFen,
    this.maxFen,
    this.overFen,
    this.underFen,
    this.error,
  });

  final int? exactFen;
  final int? minFen;
  final int? maxFen;
  final int? overFen;
  final int? underFen;
  final String? error;

  bool get hasFilter =>
      exactFen != null || minFen != null || maxFen != null || overFen != null || underFen != null;

  bool matches(int fen) {
    if (error != null) return false;
    if (exactFen != null && fen != exactFen) return false;
    if (minFen != null && fen < minFen!) return false;
    if (maxFen != null && fen > maxFen!) return false;
    if (overFen != null && fen <= overFen!) return false;
    if (underFen != null && fen >= underFen!) return false;
    return true;
  }
}
