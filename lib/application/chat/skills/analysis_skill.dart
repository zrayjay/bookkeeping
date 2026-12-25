import 'dart:convert';

import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../ledger_chat_analysis.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class AnalysisSkill implements ChatSkillPlugin {
  AnalysisSkill(this._analysis);

  final LedgerChatAnalysis _analysis;

  @override
  ChatSkill get skill => ChatSkillCatalog.analysis;

  @override
  List<ChatToolPlugin> get tools => [
        _YearTrendTool(_analysis),
        _CategoryShareTool(_analysis),
      ];
}

class _YearTrendTool implements ChatToolPlugin {
  _YearTrendTool(this._analysis);

  final LedgerChatAnalysis _analysis;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_year_trend',
        title: '年趋势',
        skillId: ChatSkillCatalog.analysis.id,
        description: '按月列出某年的收入和支出趋势。数字由应用本地计算。',
        parameters: objectSchema(
          properties: {
            'year': {'type': 'integer', 'description': '年份，默认今年，不能超过当前年'},
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    try {
      final result = await _analysis.yearTrend(year: ChatToolArgs(args).year());
      return ChatToolOutcome(
        analysis: result,
        content: jsonEncode({
          'title': result.title,
          'months': [
            for (final point in result.trend)
              {
                'label': point.label,
                'income': point.income.formatYuan(),
                'expense': point.expense.formatYuan(),
              },
          ],
        }),
      );
    } on ArgumentError catch (error) {
      return ChatToolOutcome(content: error.message?.toString() ?? '年份无效');
    }
  }
}

class _CategoryShareTool implements ChatToolPlugin {
  _CategoryShareTool(this._analysis);

  final LedgerChatAnalysis _analysis;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_category_share',
        title: '分类占比',
        skillId: ChatSkillCatalog.analysis.id,
        description: '统计某段时间各分类金额和占比。数字由应用本地计算。period 可用 week/month/year，也可写 近7天、本月、今年。',
        parameters: objectSchema(
          properties: {
            'period': stringProp('week / month / year，或 近7天 / 本月 / 今年，默认 month'),
            'month': stringProp('可选，格式 2026-12 或 2026年12月'),
            'year': {'type': 'integer', 'description': '可选年份，period 为 year 时使用'},
            'type': stringProp('expense 或 income，也可写 支出 / 收入，默认 expense'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final period = parsed.analysisPeriod();
    try {
      final result = await _analysis.categoryShare(
        period: period == 'week' || period == 'year' ? period : 'month',
        month: parsed.month(),
        year: parsed.year(),
        type: parsed.type() ?? TransactionType.expense,
      );
      return ChatToolOutcome(
        analysis: result,
        content: jsonEncode({
          'title': result.title,
          'total': result.total.formatYuan(),
          'categories': [
            for (final item in result.shares)
              {
                'name': item.categoryName,
                'amount': item.amount.formatYuan(),
                'percent': item.percent,
              },
          ],
        }),
      );
    } on ArgumentError catch (error) {
      return ChatToolOutcome(content: error.message?.toString() ?? '时间范围无效');
    }
  }
}
