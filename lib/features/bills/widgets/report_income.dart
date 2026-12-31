import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../app/theme/category_visuals.dart';
import '../../../app/widgets/app_widgets.dart' show EmptyState;
import '../../../core/money/privacy_money.dart';
import '../../../core/money/share_percent.dart';
import '../../../domain/ledger/entities/monthly_report.dart';
import 'report_card.dart';
import 'report_month_bars.dart';

/// 板块五：本月总收入、各个收入分类的占比，以及本月和前 5 个月的收入柱形图。
class ReportIncome extends StatelessWidget {
  const ReportIncome({
    super.key,
    required this.report,
    required this.hideAmounts,
  });

  final MonthlyReport report;

  /// 隐私模式：金额打码，占比和进度条照常显示。
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final categories = report.incomeCategories;
    final months = report.recentMonths;
    // 近六个月一笔收入都没有时，对比图没什么可画。
    final hasIncome = months.any((month) => month.income.fen > 0);
    // 各分类的金额加起来就是本月收入。
    final totalFen = report.income.fen;

    return ReportCard(
      key: const Key('report-income'),
      title: '收入',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('总收入', style: AppType.captionStyle(color: AppTheme.secondary)),
          const SizedBox(height: 2),
          Text(
            privacyYuan(report.income, hidden: hideAmounts),
            key: const Key('report-income-total'),
            maxLines: 1,
            style: AppType.metricStyle(weight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          if (categories.isEmpty)
            const EmptyState(
              key: Key('report-income-empty'),
              icon: Icons.savings_outlined,
              title: '本月还没有收入',
              message: '记下收入之后，这里会显示各个收入来源各占多少。',
            )
          else
            for (var i = 0; i < categories.length; i++)
              _IncomeRow(
                index: i,
                item: categories[i],
                totalFen: totalFen,
                hideAmounts: hideAmounts,
              ),
          if (hasIncome) ...[
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 14),
            Text('月收入对比', style: AppType.bodyStyle(weight: FontWeight.w700)),
            const SizedBox(height: 4),
            ReportMonthBars(
              id: 'report-income-compare',
              months: months,
              income: true,
              color: AppTheme.income,
              hideAmounts: hideAmounts,
            ),
          ],
        ],
      ),
    );
  }
}

/// 一个收入分类：类别名、占比、金额，下面一条进度条画到它的占比。
class _IncomeRow extends StatelessWidget {
  const _IncomeRow({
    required this.index,
    required this.item,
    required this.totalFen,
    required this.hideAmounts,
  });

  final int index;
  final ReportCategoryAmount item;
  final int totalFen;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final fen = item.amount.fen;
    final share = sharePercent(fen, totalFen);
    final amount = privacyYuan(item.amount, hidden: hideAmounts);
    final color = categoryVisual(item.categoryId, iconKey: item.iconKey).tint;

    return Semantics(
      label: '${item.categoryName}，占 $share，$amount',
      excludeSemantics: true,
      child: Padding(
        key: Key('report-income-category-$index'),
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      item.categoryName,
                      key: Key('report-income-category-$index-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyStyle(weight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    share,
                    key: Key('report-income-category-$index-share'),
                    style: AppType.captionStyle(),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    amount,
                    key: Key('report-income-category-$index-amount'),
                    style: AppType.amountStyle(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // 长度只用来画图：按分算出比例，不参与任何合计。
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                key: Key('report-income-category-$index-bar'),
                value: (fen / totalFen).clamp(0.0, 1.0),
                minHeight: 8,
                color: color,
                backgroundColor: AppTheme.chip,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
