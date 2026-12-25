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
import '../ledger/category_commands.dart';
import '../ledger/ledger_commands.dart';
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
  })  : _repository = repository,
        _deleteTransaction = deleteTransaction,
        _discardDraft = discardDraft,
        _deleteCategory = deleteCategory,
        _deleteAccount = deleteAccount,
        _budgetStore = budgetStore,
        _clock = clock,
        _deleteFaq = deleteFaq,
        _resetFaqs = resetFaqs,
        _resetAssistantName = resetAssistantName;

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
