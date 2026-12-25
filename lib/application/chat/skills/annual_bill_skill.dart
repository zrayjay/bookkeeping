import 'dart:convert';

import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../ledger_chat_analysis.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class AnnualBillSkill implements ChatSkillPlugin {
  AnnualBillSkill(this._analysis);

  final LedgerChatAnalysis _analysis;

  @override
  ChatSkill get skill => ChatSkillCatalog.annualBills;

  @override
  List<ChatToolPlugin> get tools => [_AnnualBillsTool(_analysis)];
}

class _AnnualBillsTool implements ChatToolPlugin {
  _AnnualBillsTool(this._analysis);

  final LedgerChatAnalysis _analysis;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_annual_bills',
        title: '年度账单',
        skillId: ChatSkillCatalog.annualBills.id,
        description: '汇总某年收入、支出、结余和各月账单。数字由应用本地计算。',
        parameters: objectSchema(
          properties: {
            'year': {'type': 'integer', 'description': '年份，默认今年，不能超过当前年'},
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    try {
      final result = await _analysis.annualBills(year: ChatToolArgs(args).year());
      return ChatToolOutcome(
        annualBill: result,
        content: jsonEncode({
          'year': result.year,
          'income': result.income.formatYuan(),
          'expense': result.expense.formatYuan(),
          'balance': result.balance.formatYuan(),
          'months': [
            for (final item in result.months)
              {
                'month': item.month,
                'income': item.income.formatYuan(),
                'expense': item.expense.formatYuan(),
                'balance': item.balance.formatYuan(),
              },
          ],
        }),
      );
    } on ArgumentError catch (error) {
      return ChatToolOutcome(content: error.message?.toString() ?? '年份无效');
    }
  }
}
