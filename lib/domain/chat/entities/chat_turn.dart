import '../../capture/entities/capture_draft.dart';
import '../../ledger/entities/account.dart';
import '../../ledger/entities/ledger_summary.dart';
import '../../ledger/entities/ledger_transaction.dart';
import '../../../core/money/money.dart';

class ChatQueryResult {
  const ChatQueryResult({
    required this.title,
    required this.income,
    required this.expense,
    required this.balance,
    required this.categories,
    required this.transactions,
  });

  final String title;
  final Money income;
  final Money expense;
  final Money balance;
  final List<CategorySpend> categories;
  final List<LedgerTransaction> transactions;
}

class ChatAssetItem {
  const ChatAssetItem({
    required this.account,
    required this.balance,
  });

  final Account account;
  final Money balance;
}

class ChatAssetResult {
  const ChatAssetResult({
    required this.total,
    required this.items,
  });

  final Money total;
  final List<ChatAssetItem> items;
}

class ChatBudgetResult {
  const ChatBudgetResult({
    required this.budget,
    required this.spent,
    required this.remaining,
  });

  final Money budget;
  final Money spent;
  final Money remaining;
}

class ChatTrendPoint {
  const ChatTrendPoint({
    required this.label,
    required this.income,
    required this.expense,
  });

  final String label;
  final Money income;
  final Money expense;
}

class ChatShareItem {
  const ChatShareItem({
    required this.categoryName,
    required this.amount,
    required this.percent,
  });

  final String categoryName;
  final Money amount;
  final String percent;
}

class ChatAnalysisResult {
  const ChatAnalysisResult({
    required this.title,
    this.trend = const [],
    this.shares = const [],
    this.total = const Money.fromFen(0),
  });

  final String title;
  final List<ChatTrendPoint> trend;
  final List<ChatShareItem> shares;
  final Money total;
}

class ChatAnnualMonth {
  const ChatAnnualMonth({
    required this.month,
    required this.income,
    required this.expense,
    required this.balance,
  });

  final int month;
  final Money income;
  final Money expense;
  final Money balance;
}

class ChatAnnualBillResult {
  const ChatAnnualBillResult({
    required this.year,
    required this.income,
    required this.expense,
    required this.balance,
    required this.months,
  });

  final int year;
  final Money income;
  final Money expense;
  final Money balance;
  final List<ChatAnnualMonth> months;
}

class ChatCompareResult {
  const ChatCompareResult({
    required this.currentTitle,
    required this.previousTitle,
    required this.currentExpense,
    required this.previousExpense,
    required this.currentIncome,
    required this.previousIncome,
    required this.expenseDelta,
    required this.incomeDelta,
  });

  final String currentTitle;
  final String previousTitle;
  final Money currentExpense;
  final Money previousExpense;
  final Money currentIncome;
  final Money previousIncome;
  final Money expenseDelta;
  final Money incomeDelta;
}

enum ChatRecordAction { created, updated, deleted }

enum ChatPendingKind {
  deleteEntry,
  setBudget,
  discardDraft,
  deleteCategory,
  deleteAccount,
  deleteFaq,
  resetFaqs,
  resetAssistantName,
  deleteRecurring,
  skipRecurring,
  setCategoryBudget,
  batchRecategorize,
  batchReaccount,
  batchDelete,
  undoImport,
}

class ChatExportResult {
  const ChatExportResult({
    required this.fileName,
    required this.bytes,
  });

  final String fileName;
  final List<int> bytes;
}

class ChatPendingAction {
  const ChatPendingAction({
    required this.kind,
    required this.title,
    required this.detail,
    required this.payload,
  });

  final ChatPendingKind kind;
  final String title;
  final String detail;
  final Map<String, String> payload;
}

class ChatTurn {
  const ChatTurn({
    required this.reply,
    this.query,
    this.recorded,
    this.draft,
    this.assets,
    this.budget,
    this.compare,
    this.analysis,
    this.annualBill,
    this.pending,
    this.export,
    this.usedTools = const [],
    this.mutatedLedger = false,
    this.mutatedSettings = false,
    this.recordAction,
  });

  final String reply;
  final ChatQueryResult? query;
  final LedgerTransaction? recorded;
  final CaptureDraft? draft;
  final ChatAssetResult? assets;
  final ChatBudgetResult? budget;
  final ChatCompareResult? compare;
  final ChatAnalysisResult? analysis;
  final ChatAnnualBillResult? annualBill;
  final ChatPendingAction? pending;
  final ChatExportResult? export;
  final List<String> usedTools;
  final bool mutatedLedger;
  final bool mutatedSettings;
  final ChatRecordAction? recordAction;

  ChatTurn copyWith({
    String? reply,
    ChatPendingAction? pending,
    bool clearPending = false,
  }) {
    return ChatTurn(
      reply: reply ?? this.reply,
      query: query,
      recorded: recorded,
      draft: draft,
      assets: assets,
      budget: budget,
      compare: compare,
      analysis: analysis,
      annualBill: annualBill,
      pending: clearPending ? null : pending ?? this.pending,
      export: export,
      usedTools: usedTools,
      mutatedLedger: mutatedLedger,
      mutatedSettings: mutatedSettings,
      recordAction: recordAction,
    );
  }
}
