import 'dart:convert';

import '../../../core/money/money.dart';
import '../../../core/time/clock.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../../domain/ledger/services/ledger_calculator.dart';
import '../../../infrastructure/settings/budget_store.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class BudgetSkill implements ChatSkillPlugin {
  BudgetSkill({
    required LedgerRepository repository,
    required BudgetStore budgetStore,
    required Clock clock,
  })  : _repository = repository,
        _budgetStore = budgetStore,
        _clock = clock;

  final LedgerRepository _repository;
  final BudgetStore _budgetStore;
  final Clock _clock;

  @override
  ChatSkill get skill => ChatSkillCatalog.budget;

  @override
  List<ChatToolPlugin> get tools => [
        _QueryBudgetTool(this),
        _SetBudgetTool(this),
      ];
}

class _QueryBudgetTool implements ChatToolPlugin {
  _QueryBudgetTool(this._skill);

  final BudgetSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_budget',
        title: '查看预算',
        skillId: ChatSkillCatalog.budget.id,
        description: '查看本月预算、已支出和剩余。数字由应用本地计算。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final result = await _skill._current();
    return ChatToolOutcome(
      budget: result,
      content: jsonEncode({
        'budget': result.budget.formatYuan(),
        'spent': result.spent.formatYuan(),
        'remaining': result.remaining.formatYuan(),
        'configured': result.budget.fen > 0,
      }),
    );
  }
}

class _SetBudgetTool implements ChatToolPlugin {
  _SetBudgetTool(this._skill);

  final BudgetSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'set_budget',
        title: '设置预算',
        skillId: ChatSkillCatalog.budget.id,
        description: '申请设置本月预算金额。传入 0 表示取消预算。真正写入要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['amountYuan'],
          properties: {
            'amountYuan': stringProp('预算金额，0 表示取消'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final raw = ChatToolArgs(args).string('amountYuan');
    late final int fen;
    if (raw == '0' || raw == '0.0' || raw == '0.00') {
      fen = 0;
    } else {
      final parsed = Money.parseYuan(raw);
      if (parsed.isFailure) {
        return ChatToolOutcome(content: parsed.failure.message);
      }
      if (parsed.requireValue.fen <= 0) {
        return const ChatToolOutcome(content: '预算必须大于 0，取消预算请传 0。');
      }
      fen = parsed.requireValue.fen;
    }
    final current = await _skill._current();
    return ChatToolOutcome(
      budget: current,
      pending: ChatPendingAction(
        kind: ChatPendingKind.setBudget,
        title: fen == 0 ? '确认取消本月预算？' : '确认修改本月预算？',
        detail: fen == 0 ? '取消后不再显示预算进度。' : '新预算 ${Money.fromFen(fen).formatYuan()}',
        payload: {'fen': '$fen'},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'budget': Money.fromFen(fen).formatYuan(),
        'message': '改预算前需要用户确认，预算还没有改。',
      }),
    );
  }
}

extension on BudgetSkill {
  Future<ChatBudgetResult> _current() async {
    final fen = await _budgetStore.loadMonthlyFen();
    final transactions = await _repository.listTransactions();
    final categories = await _repository.listCategories();
    final summary = const LedgerCalculator().summarize(
      transactions: transactions,
      categories: categories,
      now: _clock.now(),
    );
    final budget = Money.fromFen(fen);
    return ChatBudgetResult(
      budget: budget,
      spent: summary.monthExpense,
      remaining: Money.fromFen(fen - summary.monthExpense.fen),
    );
  }
}
