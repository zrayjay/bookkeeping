import '../../core/error/app_failure.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/ledger_calculator.dart';
import '../../infrastructure/settings/budget_store.dart';
import '../capture/capture_commands.dart';
import '../ledger/account_commands.dart';
import '../ledger/category_budget_commands.dart';
import '../ledger/category_commands.dart';
import '../ledger/delete_transactions.dart';
import '../ledger/ledger_commands.dart';
import '../ledger/reaccount_transactions.dart';
import '../ledger/recategorize_transactions.dart';
import '../ledger/recurring_commands.dart';
import '../ledger/undo_import_batch.dart';
import 'assistant_profile_commands.dart';
import 'chat_faq_commands.dart';

class ChatPendingExecutor {
  ChatPendingExecutor({
    required LedgerRepository repository,
    required DeleteTransaction deleteTransaction,
    required DiscardDraft discardDraft,
    required DeleteCategory deleteCategory,
    required DeleteAccount deleteAccount,
    required BudgetStore budgetStore,
    required Clock clock,
    DeleteChatFaq? deleteFaq,
    ResetChatFaqs? resetFaqs,
    ResetAssistantName? resetAssistantName,
    DeleteRecurringRule? deleteRecurring,
    SkipDueRecurringBill? skipRecurring,
    SaveCategoryBudget? saveCategoryBudget,
    RecategorizeTransactions? recategorizeTransactions,
    ReaccountTransactions? reaccountTransactions,
    DeleteTransactions? deleteTransactions,
    UndoImportBatch? undoImportBatch,
  })  : _repository = repository,
        _deleteTransaction = deleteTransaction,
        _discardDraft = discardDraft,
        _deleteCategory = deleteCategory,
        _deleteAccount = deleteAccount,
        _budgetStore = budgetStore,
        _clock = clock,
        _deleteFaq = deleteFaq,
        _resetFaqs = resetFaqs,
        _resetAssistantName = resetAssistantName,
        _deleteRecurring = deleteRecurring,
        _skipRecurring = skipRecurring,
        _saveCategoryBudget = saveCategoryBudget,
        _recategorizeTransactions = recategorizeTransactions,
        _reaccountTransactions = reaccountTransactions,
        _deleteTransactions = deleteTransactions,
        _undoImportBatch = undoImportBatch;

  final LedgerRepository _repository;
  final DeleteTransaction _deleteTransaction;
  final DiscardDraft _discardDraft;
  final DeleteCategory _deleteCategory;
  final DeleteAccount _deleteAccount;
  final BudgetStore _budgetStore;
  final Clock _clock;
  final DeleteChatFaq? _deleteFaq;
  final ResetChatFaqs? _resetFaqs;
  final ResetAssistantName? _resetAssistantName;
  final DeleteRecurringRule? _deleteRecurring;
  final SkipDueRecurringBill? _skipRecurring;
  final SaveCategoryBudget? _saveCategoryBudget;
  final RecategorizeTransactions? _recategorizeTransactions;
  final ReaccountTransactions? _reaccountTransactions;
  final DeleteTransactions? _deleteTransactions;
  final UndoImportBatch? _undoImportBatch;

  Future<Result<ChatTurn>> confirm(ChatPendingAction pending) async {
    switch (pending.kind) {
      case ChatPendingKind.deleteEntry:
        return _deleteEntry(pending);
      case ChatPendingKind.setBudget:
        return _setBudget(pending);
      case ChatPendingKind.discardDraft:
        return _discard(pending);
      case ChatPendingKind.deleteCategory:
        return _deleteCategoryAction(pending);
      case ChatPendingKind.deleteAccount:
        return _deleteAccountAction(pending);
      case ChatPendingKind.deleteFaq:
        return _deleteFaqAction(pending);
      case ChatPendingKind.resetFaqs:
        return _resetFaqsAction();
      case ChatPendingKind.resetAssistantName:
        return _resetAssistantNameAction();
      case ChatPendingKind.deleteRecurring:
        return _deleteRecurringAction(pending);
      case ChatPendingKind.skipRecurring:
        return _skipRecurringAction(pending);
      case ChatPendingKind.setCategoryBudget:
        return _setCategoryBudgetAction(pending);
      case ChatPendingKind.batchRecategorize:
        return _batchRecategorizeAction(pending);
      case ChatPendingKind.batchReaccount:
        return _batchReaccountAction(pending);
      case ChatPendingKind.batchDelete:
        return _batchDeleteAction(pending);
      case ChatPendingKind.undoImport:
        return _undoImportAction(pending);
    }
  }

  Future<Result<ChatTurn>> _deleteEntry(ChatPendingAction pending) async {
    final id = pending.payload['id'] ?? '';
    final existing = await _repository.findTransaction(id);
    if (existing == null) {
      return const Failure(AppFailure(FailureCode.notFound, '这笔账单已经不在了'));
    }
    await _deleteTransaction.call(existing.id);
    return Success(
      ChatTurn(
        reply: '已删除 ${existing.merchant} ${existing.amount.formatYuan()}',
        recorded: existing,
        usedTools: const ['delete_entry'],
        mutatedLedger: true,
        recordAction: ChatRecordAction.deleted,
      ),
    );
  }

  Future<Result<ChatTurn>> _setBudget(ChatPendingAction pending) async {
    final fen = int.tryParse(pending.payload['fen'] ?? '') ?? -1;
    if (fen < 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '预算金额无效'));
    }
    await _budgetStore.saveMonthlyFen(fen);
    final budget = await _currentBudget();
    return Success(
      ChatTurn(
        reply: fen == 0 ? '已取消本月预算。' : '本月预算已改为 ${budget.budget.formatYuan()}。',
        budget: budget,
        usedTools: const ['set_budget'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _discard(ChatPendingAction pending) async {
    final id = pending.payload['id'] ?? '';
    final current = await _repository.findDraft(id);
    if (current == null) {
      return const Failure(AppFailure(FailureCode.notFound, '这条待确认已经处理过了'));
    }
    await _discardDraft.call(id);
    return Success(
      ChatTurn(
        reply: '已丢弃 ${current.merchant} ${current.amount.formatYuan()}',
        usedTools: const ['discard_draft'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _deleteCategoryAction(ChatPendingAction pending) async {
    final id = pending.payload['id'] ?? '';
    final deleted = await _deleteCategory.call(id);
    if (deleted is Failure<void>) {
      return Failure(deleted.failure);
    }
    return Success(
      ChatTurn(
        reply: '已删除分类 ${pending.detail}',
        usedTools: const ['delete_category'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _deleteAccountAction(ChatPendingAction pending) async {
    final id = pending.payload['id'] ?? '';
    final deleted = await _deleteAccount.call(id);
    if (deleted is Failure<void>) {
      return Failure(deleted.failure);
    }
    return Success(
      ChatTurn(
        reply: '已删除支付方式 ${pending.detail}',
        usedTools: const ['delete_account'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _deleteFaqAction(ChatPendingAction pending) async {
    final deleteFaq = _deleteFaq;
    if (deleteFaq == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '常见问题技能不可用'));
    }
    final id = pending.payload['id'] ?? '';
    final deleted = await deleteFaq.call(id);
    if (deleted is Failure<void>) {
      return Failure(deleted.failure);
    }
    return Success(
      ChatTurn(
        reply: '已删除常见问题 ${pending.detail}',
        usedTools: const ['delete_faq'],
        mutatedSettings: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _resetFaqsAction() async {
    final resetFaqs = _resetFaqs;
    if (resetFaqs == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '常见问题技能不可用'));
    }
    await resetFaqs.call();
    return const Success(
      ChatTurn(
        reply: '已恢复默认常见问题。',
        usedTools: ['reset_faqs'],
        mutatedSettings: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _resetAssistantNameAction() async {
    final resetName = _resetAssistantName;
    if (resetName == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '助手名字技能不可用'));
    }
    final profile = await resetName.call();
    return Success(
      ChatTurn(
        reply: '助手名字已恢复为 ${profile.name}。',
        usedTools: const ['reset_assistant_name'],
        mutatedSettings: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _deleteRecurringAction(ChatPendingAction pending) async {
    final deleteRecurring = _deleteRecurring;
    if (deleteRecurring == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '周期账技能不可用'));
    }
    final deleted = await deleteRecurring.call(pending.payload['id'] ?? '');
    if (deleted is Failure<void>) {
      return Failure(deleted.failure);
    }
    return Success(
      ChatTurn(
        reply: '已删除周期账 ${pending.detail}',
        usedTools: const ['delete_recurring'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _skipRecurringAction(ChatPendingAction pending) async {
    final skipRecurring = _skipRecurring;
    if (skipRecurring == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '周期账技能不可用'));
    }
    final dueAt = DateTime.tryParse(pending.payload['dueAt'] ?? '');
    if (dueAt == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '到期日无效'));
    }
    final skipped = await skipRecurring.call(
      ruleId: pending.payload['id'] ?? '',
      dueAt: dueAt,
    );
    if (skipped is Failure<void>) {
      return Failure(skipped.failure);
    }
    return Success(
      ChatTurn(
        reply: '已跳过周期账 ${pending.detail}',
        usedTools: const ['skip_recurring'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _setCategoryBudgetAction(ChatPendingAction pending) async {
    final saveCategoryBudget = _saveCategoryBudget;
    if (saveCategoryBudget == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '分类预算技能不可用'));
    }
    final fen = int.tryParse(pending.payload['fen'] ?? '') ?? -1;
    if (fen < 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '预算金额无效'));
    }
    final saved = await saveCategoryBudget.call(
      categoryId: pending.payload['categoryId'] ?? '',
      amountYuan: fen == 0 ? '0' : Money.fromFen(fen).formatYuan(withSymbol: false),
    );
    if (saved is Failure<void>) {
      return Failure(saved.failure);
    }
    return Success(
      ChatTurn(
        reply: fen == 0 ? '已取消分类预算。' : '分类预算已改为 ${Money.fromFen(fen).formatYuan()}。',
        usedTools: const ['set_category_budget'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _batchRecategorizeAction(ChatPendingAction pending) async {
    final recategorize = _recategorizeTransactions;
    if (recategorize == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '账单整理技能不可用'));
    }
    final updated = await recategorize.call(
      RecategorizeTransactionsCommand(
        ids: _ids(pending),
        categoryId: pending.payload['categoryId'] ?? '',
      ),
    );
    if (updated is Failure<RecategorizeTransactionsResult>) {
      return Failure(updated.failure);
    }
    return Success(
      ChatTurn(
        reply: '已把 ${updated.requireValue.updated} 笔账单改分类。',
        usedTools: const ['batch_recategorize'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _batchReaccountAction(ChatPendingAction pending) async {
    final reaccount = _reaccountTransactions;
    if (reaccount == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '账单整理技能不可用'));
    }
    final updated = await reaccount.call(
      ReaccountTransactionsCommand(
        ids: _ids(pending),
        accountId: pending.payload['accountId'] ?? '',
      ),
    );
    if (updated is Failure<ReaccountTransactionsResult>) {
      return Failure(updated.failure);
    }
    return Success(
      ChatTurn(
        reply: '已把 ${updated.requireValue.updated} 笔账单改支付方式。',
        usedTools: const ['batch_reaccount'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _batchDeleteAction(ChatPendingAction pending) async {
    final deleteTransactions = _deleteTransactions;
    if (deleteTransactions == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '账单整理技能不可用'));
    }
    final deleted = await deleteTransactions.call(_ids(pending));
    if (deleted is Failure<DeleteTransactionsResult>) {
      return Failure(deleted.failure);
    }
    return Success(
      ChatTurn(
        reply: '已删除 ${deleted.requireValue.deleted.length} 笔账单。',
        usedTools: const ['batch_delete'],
        mutatedLedger: true,
      ),
    );
  }

  Future<Result<ChatTurn>> _undoImportAction(ChatPendingAction pending) async {
    final undoImport = _undoImportBatch;
    if (undoImport == null) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '导入记录技能不可用'));
    }
    final undone = await undoImport.call(
      UndoImportBatchCommand(
        batchId: pending.payload['id'] ?? '',
        includeModified: pending.payload['includeModified'] == 'true',
      ),
    );
    if (undone is Failure<UndoImportBatchResult>) {
      return Failure(undone.failure);
    }
    return Success(
      ChatTurn(
        reply: '已撤销导入，删除 ${undone.requireValue.deleted.length} 笔账单。',
        usedTools: const ['undo_import_batch'],
        mutatedLedger: true,
      ),
    );
  }

  List<String> _ids(ChatPendingAction pending) {
    return [
      for (final id in (pending.payload['ids'] ?? '').split(','))
        if (id.trim().isNotEmpty) id.trim(),
    ];
  }

  Future<ChatBudgetResult> _currentBudget() async {
    final fen = await _budgetStore.loadMonthlyFen();
    final transactions = await _repository.listTransactions();
    final categories = await _repository.listCategories();
    final summary = const LedgerCalculator().summarize(
      transactions: transactions,
      categories: categories,
      now: _clock.now(),
    );
    return ChatBudgetResult(
      budget: Money.fromFen(fen),
      spent: summary.monthExpense,
      remaining: Money.fromFen(fen - summary.monthExpense.fen),
    );
  }
}
