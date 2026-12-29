import 'dart:convert';

import '../../../core/money/money.dart';
import '../../../core/time/clock.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/ports/category_budget_store.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../../domain/ledger/entities/category_budget.dart';
import '../../../domain/ledger/services/category_budget_calculator.dart';
import 'chat_name_match.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class CategoryBudgetSkill implements ChatSkillPlugin {
  CategoryBudgetSkill({
    required LedgerRepository repository,
    required CategoryBudgetStore store,
    required Clock clock,
  })  : _repository = repository,
        _store = store,
        _clock = clock;

  final LedgerRepository _repository;
  final CategoryBudgetStore _store;
  final Clock _clock;

  @override
  ChatSkill get skill => ChatSkillCatalog.categoryBudget;

  @override
  List<ChatToolPlugin> get tools => [
        _QueryCategoryBudgetsTool(this),
        _SetCategoryBudgetTool(this),
      ];
}

class _QueryCategoryBudgetsTool implements ChatToolPlugin {
  _QueryCategoryBudgetsTool(this._skill);

  final CategoryBudgetSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_category_budgets',
        title: '查看分类预算',
        skillId: ChatSkillCatalog.categoryBudget.id,
        description: '查看本月各支出分类的预算、已花和剩余。数字由应用本地计算。',
        parameters: objectSchema(
          properties: {
            'category': stringProp('可选，只看某一个支出分类'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final category = ChatToolArgs(args).string('category');
    final items = await _skill._progress();
    if (category.isNotEmpty) {
      final categories = await _skill._repository.listCategories();
      final matched = matchCategoryByName(
        categories,
        category,
        type: TransactionType.expense,
      );
      if (matched == null) {
        return const ChatToolOutcome(content: '没有找到这个支出分类');
      }
      final filtered = [
        for (final item in items)
          if (item.categoryId == matched.id) item,
      ];
      if (filtered.isEmpty) {
        return ChatToolOutcome(content: '${matched.name}还没有设置预算');
      }
      return ChatToolOutcome(content: jsonEncode(_budgetJson(filtered)));
    }
    return ChatToolOutcome(content: jsonEncode(_budgetJson(items)));
  }
}

class _SetCategoryBudgetTool implements ChatToolPlugin {
  _SetCategoryBudgetTool(this._skill);

  final CategoryBudgetSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'set_category_budget',
        title: '设置分类预算',
        skillId: ChatSkillCatalog.categoryBudget.id,
        description: '申请设置或取消某个支出分类的本月预算。传入 0 表示取消。真正写入要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['category', 'amountYuan'],
          properties: {
            'category': stringProp('支出分类名'),
            'amountYuan': stringProp('预算金额，0 表示取消'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final categories = await _skill._repository.listCategories();
    final category = matchCategoryByName(
      categories,
      parsed.string('category'),
      type: TransactionType.expense,
    );
    if (category == null) {
      return const ChatToolOutcome(content: '没有找到这个支出分类');
    }
    final raw = parsed.string('amountYuan');
    late final int fen;
    if (raw == '0' || raw == '0.0' || raw == '0.00' || raw.isEmpty) {
      if (raw.isEmpty) {
        return const ChatToolOutcome(content: '请提供分类预算金额，取消请传 0');
      }
      fen = 0;
    } else {
      final amount = Money.parseYuan(raw);
      if (amount.isFailure) {
        return ChatToolOutcome(content: amount.failure.message);
      }
      if (amount.requireValue.fen <= 0) {
        return const ChatToolOutcome(content: '预算必须大于 0，取消预算请传 0。');
      }
      fen = amount.requireValue.fen;
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.setCategoryBudget,
        title: fen == 0 ? '确认取消${category.name}预算？' : '确认设置${category.name}预算？',
        detail: fen == 0 ? '取消后不再显示这个分类的预算进度。' : '新预算 ${Money.fromFen(fen).formatYuan()}',
        payload: {
          'categoryId': category.id,
          'fen': '$fen',
        },
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'category': category.name,
        'budget': Money.fromFen(fen).formatYuan(),
        'message': '改分类预算前需要用户确认，预算还没有改。',
      }),
    );
  }
}

Map<String, dynamic> _budgetJson(List<CategoryBudgetProgress> items) {
  return {
    'count': items.length,
    'items': [
      for (final item in items)
        {
          'category': item.categoryName,
          'budget': Money.fromFen(item.budgetFen).formatYuan(),
          'spent': Money.fromFen(item.spentFen).formatYuan(),
          'remaining': Money.fromFen(item.remainingFen).formatYuan(),
          'overspent': item.overspent,
        },
    ],
  };
}

extension on CategoryBudgetSkill {
  Future<List<CategoryBudgetProgress>> _progress() async {
    await _repository.ensureSeeded();
    final now = _clock.now();
    return const CategoryBudgetCalculator().summarize(
      categories: await _repository.listCategories(),
      transactions: await _repository.listTransactions(),
      budgets: await _store.load(),
      month: DateTime(now.year, now.month),
    );
  }
}
