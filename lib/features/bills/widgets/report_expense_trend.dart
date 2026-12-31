import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../app/widgets/ledger_charts.dart';
import '../../../core/money/privacy_money.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';
import '../../../domain/ledger/entities/monthly_report.dart';
import 'ranking_row.dart';
import 'report_card.dart';

/// 把一个月每天的支出变成折线图上的点。
///
/// 被退款冲成负数的日子按 0 画，当天的金额在下面照实显示。
List<ChartPoint> trendPoints(MonthlyReport report) {
  return [
    for (final day in report.days)
      ChartPoint(
        axisLabel: '${day.day}',
        detailLabel: '${day.day}日',
        value: math.max(day.expense.fen, 0),
      ),
  ];
}

/// 折线图默认选中的是最近一个有支出的日子；一天都没有时是最后一天。
int defaultTrendDay(MonthlyReport report) {
  final days = report.days;
  for (var i = days.length - 1; i >= 0; i--) {
    if (days[i].expense.fen > 0) return i;
  }
  return days.length - 1;
}

/// 板块三：单日支出最高、均支出、本月支出，每天支出的折线图，
/// 以及选中那天的最大几笔和当日总支出。
class ReportExpenseTrend extends StatefulWidget {
  const ReportExpenseTrend({
    super.key,
    required this.report,
    required this.categories,
    required this.hideAmounts,
    required this.onOpenTransaction,
  });

  final MonthlyReport report;

  /// 账本的分类，用来查每天那几笔的分类名和图标。
  final List<Category> categories;

  /// 隐私模式：金额打码。
  final bool hideAmounts;

  /// 点当天的一笔，进去改这笔账。
  final ValueChanged<LedgerTransaction> onOpenTransaction;

  @override
  State<ReportExpenseTrend> createState() => _ReportExpenseTrendState();
}

class _ReportExpenseTrendState extends State<ReportExpenseTrend> {
  late int _selected = defaultTrendDay(widget.report);

  @override
  void didUpdateWidget(covariant ReportExpenseTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换了月份，原来选中的日子就不一定是同一天了。
    if (widget.report.month != oldWidget.report.month) {
      _selected = defaultTrendDay(widget.report);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final peak = report.peakDay;
    // 这个月没有花过钱，没有什么可画的。
    if (peak == null) return const SizedBox.shrink();

    final hideAmounts = widget.hideAmounts;
    final days = report.days;
    final known = {
      for (final category in widget.categories) category.id: category,
    };
    // 数据刷新之后天数可能变了，选中的日子不能越界。
    final selected = days[_selected.clamp(0, days.length - 1)];
    final top = selected.topExpenses;

    return ReportCard(
      key: const Key('report-expense-trend'),
      title: '支出趋势',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _TrendStat(
                  id: 'report-trend-peak',
                  label: '单日支出最高',
                  value: privacyYuan(peak.expense, hidden: hideAmounts),
                  hint: '${peak.day}日',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TrendStat(
                  id: 'report-trend-average',
                  label: '均支出',
                  value: privacyYuan(
                    report.averageDayExpense,
                    hidden: hideAmounts,
                  ),
                  hint: '按 ${days.length} 天算',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TrendStat(
                  id: 'report-trend-total',
                  label: '本月支出',
                  value: privacyYuan(report.expense, hidden: hideAmounts),
                  hint: '共 ${report.expenseRanking.length} 笔',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            key: const Key('report-trend-chart'),
            height: 190,
            child: TrendChart(
              points: trendPoints(report),
              selectedIndex: days.indexOf(selected),
              color: AppTheme.expense,
              axisLabels: dayAxisLabels(days.length),
              hideAmounts: hideAmounts,
              onSelect: (index) => setState(() => _selected = index),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            key: const Key('report-day-panel'),
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            decoration: BoxDecoration(
              color: AppTheme.expense.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '${selected.day}日',
                      key: const Key('report-day-title'),
                      style: AppType.bodyStyle(weight: FontWeight.w800),
                    ),
                    const Spacer(),
                    Text(
                      '当日总支出',
                      style: AppType.captionStyle(color: AppTheme.secondary),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      privacyYuan(selected.expense, hidden: hideAmounts),
                      key: const Key('report-day-total'),
                      style: AppType.amountStyle(),
                    ),
                  ],
                ),
                if (top.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
                    child: Text(
                      '这天没有支出',
                      key: const Key('report-day-empty'),
                      style: AppType.captionStyle(),
                    ),
                  )
                else ...[
                  const SizedBox(height: 6),
                  for (var i = 0; i < top.length; i++)
                    RankingRow(
                      id: 'report-day-row-$i',
                      rank: i + 1,
                      transaction: top[i],
                      categoryName: known[top[i].categoryId]?.name ?? '未分类',
                      categoryIconKey: known[top[i].categoryId]?.iconKey ?? '',
                      hideAmounts: hideAmounts,
                      // 都是同一天的账，不用再写几号。
                      showDay: false,
                      onTap: () => widget.onOpenTransaction(top[i]),
                    ),
                  // 列满了说明这一天可能还有别的账，合计会比列出来的多。
                  if (top.length == dayTopExpenseCount)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                      child: Text(
                        '只列当天最大的 $dayTopExpenseCount 笔',
                        key: const Key('report-day-more'),
                        style: AppType.captionStyle(),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 三个小数字里的一格：名称、金额、一行说明。
class _TrendStat extends StatelessWidget {
  const _TrendStat({
    required this.id,
    required this.label,
    required this.value,
    required this.hint,
  });

  final String id;
  final String label;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) {
    // 窄屏上一格放不下一行字时整体缩小，不折行也不溢出。
    Widget shrink(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: child,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.canvas,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          shrink(
            Text(
              label,
              key: Key('$id-label'),
              maxLines: 1,
              style: AppType.captionStyle(color: AppTheme.secondary),
            ),
          ),
          const SizedBox(height: 4),
          shrink(
            Text(
              value,
              key: Key(id),
              maxLines: 1,
              style: AppType.metricStyle(),
            ),
          ),
          const SizedBox(height: 2),
          shrink(
            Text(
              hint,
              key: Key('$id-hint'),
              maxLines: 1,
              style: AppType.captionStyle(),
            ),
          ),
        ],
      ),
    );
  }
}
