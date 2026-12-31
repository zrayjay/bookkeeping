import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../app/theme/category_visuals.dart';
import '../../../app/widgets/app_widgets.dart' show EmptyState;
import '../../../core/money/privacy_money.dart';
import '../../../domain/ledger/entities/monthly_report.dart';
import 'report_card.dart';
import 'report_month_bars.dart';

/// 板块四：本月和前 5 个月的支出柱形图，以及本月前三个分类和上月的对比。
class ReportExpenseCompare extends StatelessWidget {
  const ReportExpenseCompare({
    super.key,
    required this.report,
    required this.hideAmounts,
  });

  final MonthlyReport report;

  /// 隐私模式：金额打码，多了还是少了照常说。
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final months = report.recentMonths;
    if (months.every((month) => month.expense.fen <= 0)) {
      return const ReportCard(
        key: Key('report-expense-compare'),
        title: '月支出对比',
        child: EmptyState(
          icon: Icons.bar_chart_rounded,
          title: '近六个月还没有支出',
          message: '记下支出之后，这里会显示每个月花了多少，以及分类比上月多了还是少了。',
        ),
      );
    }

    final comparisons = report.categoryComparisons;
    return ReportCard(
      key: const Key('report-expense-compare'),
      title: '月支出对比',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportMonthBars(
            id: 'report-compare',
            months: months,
            income: false,
            color: AppTheme.expense,
            hideAmounts: hideAmounts,
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 14),
          Text('分类较上月', style: AppType.bodyStyle(weight: FontWeight.w700)),
          const SizedBox(height: 4),
          if (comparisons.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                '本月还没有支出，暂无对比',
                key: const Key('report-compare-empty'),
                style: AppType.captionStyle(),
              ),
            )
          else
            for (var i = 0; i < comparisons.length; i++)
              _CompareRow(
                index: i,
                comparison: comparisons[i],
                hideAmounts: hideAmounts,
              ),
        ],
      ),
    );
  }
}

/// 分类对比里的一行：颜色点、类别名、本月金额、比上月多了还是少了。
class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.index,
    required this.comparison,
    required this.hideAmounts,
  });

  final int index;
  final CategoryComparison comparison;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final current = comparison.current;
    final change = comparison.change.fen;
    // 箭头用颜色表示多了还是少了，文字也写明白，不只靠颜色。
    final (
      IconData icon,
      Color iconColor,
      String text,
    ) = comparison.previousAmount.fen == 0
        ? (Icons.add_rounded, AppTheme.copper, '上月无支出')
        : switch (change) {
            > 0 => (
              Icons.arrow_upward_rounded,
              AppTheme.clay,
              '多了 ${privacyYuan(comparison.change.abs(), hidden: hideAmounts)}',
            ),
            < 0 => (
              Icons.arrow_downward_rounded,
              AppTheme.pine,
              '少了 ${privacyYuan(comparison.change.abs(), hidden: hideAmounts)}',
            ),
            _ => (Icons.horizontal_rule_rounded, AppTheme.muted, '持平'),
          };
    final amount = privacyYuan(current.amount, hidden: hideAmounts);

    return Semantics(
      label: '${current.categoryName}，本月 $amount，$text',
      excludeSemantics: true,
      child: Container(
        key: Key('report-compare-category-$index'),
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: categoryVisual(
                  current.categoryId,
                  iconKey: current.iconKey,
                ).tint,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              flex: 2,
              child: Text(
                current.categoryName,
                key: Key('report-compare-category-$index-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodyStyle(weight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              amount,
              key: Key('report-compare-category-$index-amount'),
              style: AppType.amountStyle(),
            ),
            const SizedBox(width: 10),
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 2),
            // 窄屏上名称和这句一起让位，名称先省略，金额尽量留全。
            Flexible(
              flex: 3,
              child: Text(
                text,
                key: Key('report-compare-category-$index-change'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.captionStyle(
                  color: AppTheme.ink,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
