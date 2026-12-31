import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../app/theme/category_visuals.dart';
import '../../../app/widgets/app_widgets.dart' show EmptyState;
import '../../../app/widgets/ledger_charts.dart';
import '../../../core/money/privacy_money.dart';
import '../../../core/money/share_percent.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';
import '../../../domain/ledger/entities/monthly_report.dart';
import 'ranking_row.dart';
import 'report_card.dart';

/// 板块二：支出构成（扇形图和分类列表），下面是支出排行的前几名。
class ReportExpenseBreakdown extends StatefulWidget {
  const ReportExpenseBreakdown({
    super.key,
    required this.report,
    required this.categories,
    required this.hideAmounts,
    required this.onOpenTransaction,
    required this.onOpenRanking,
  });

  final MonthlyReport report;

  /// 账本的分类，用来查排行里每一笔的分类名和图标。
  final List<Category> categories;

  /// 隐私模式：金额打码，占比照常显示。
  final bool hideAmounts;

  /// 点排行里的一笔，进去改这笔账。
  final ValueChanged<LedgerTransaction> onOpenTransaction;

  /// 点「查看更多」，进去看这个月完整的排行。
  final VoidCallback onOpenRanking;

  @override
  State<ReportExpenseBreakdown> createState() => _ReportExpenseBreakdownState();
}

class _ReportExpenseBreakdownState extends State<ReportExpenseBreakdown> {
  /// 选中的分类在支出分类里排第几；没有选中时是 null，扇形图中间显示合计。
  int? _selected;

  @override
  void didUpdateWidget(covariant ReportExpenseBreakdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换了月份，上次选中的分类就不一定是同一个了。
    if (widget.report.month != oldWidget.report.month) _selected = null;
  }

  /// 点扇区或点分类行：选中它；点的是已经选中的，就取消选中。
  void _select(int index) {
    setState(() => _selected = _selected == index ? null : index);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final categories = report.expenseCategories;
    if (categories.isEmpty) {
      return const ReportCard(
        key: Key('report-expense-breakdown'),
        title: '支出构成',
        child: EmptyState(
          icon: Icons.pie_chart_outline_rounded,
          title: '本月还没有支出',
          message: '记下支出之后，这里会显示各类别占了多少、花得最多的几笔。',
        ),
      );
    }

    // 各分类的金额加起来就是本月支出。
    final totalFen = report.expense.fen;
    final selectedIndex = _selected;
    final selected = selectedIndex == null ? null : categories[selectedIndex];
    final ranking = report.expenseRanking;
    final known = {
      for (final category in widget.categories) category.id: category,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportCard(
          key: const Key('report-expense-breakdown'),
          title: '支出构成',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 168,
                child: ClipRect(
                  child: CategoryShareChart(
                    detectorKey: const Key('report-expense-donut'),
                    slices: [
                      for (final category in categories)
                        ShareSlice(
                          color: categoryVisual(
                            category.categoryId,
                            iconKey: category.iconKey,
                          ).tint,
                          fen: category.amount.fen,
                        ),
                    ],
                    selectedIndex: selectedIndex,
                    onSelect: _select,
                    centerTitle: selected?.categoryName ?? '支出合计',
                    centerValue: selected == null
                        ? privacyYuan(
                            report.expense,
                            hidden: widget.hideAmounts,
                          )
                        : sharePercent(selected.amount.fen, totalFen),
                    centerHint: selected == null
                        ? '${categories.length} 个分类'
                        : privacyYuan(
                            selected.amount,
                            hidden: widget.hideAmounts,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < categories.length; i++)
                _CategoryRow(
                  index: i,
                  color: categoryVisual(
                    categories[i].categoryId,
                    iconKey: categories[i].iconKey,
                  ).tint,
                  name: categories[i].categoryName,
                  share: sharePercent(categories[i].amount.fen, totalFen),
                  amount: privacyYuan(
                    categories[i].amount,
                    hidden: widget.hideAmounts,
                  ),
                  selected: i == selectedIndex,
                  onTap: () => _select(i),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ReportCard(
          key: const Key('report-expense-ranking'),
          title: '支出排行',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (
                var i = 0;
                i < rankingPreviewCount && i < ranking.length;
                i++
              )
                RankingRow(
                  id: 'report-ranking-row-$i',
                  rank: i + 1,
                  transaction: ranking[i],
                  categoryName: known[ranking[i].categoryId]?.name ?? '未分类',
                  categoryIconKey: known[ranking[i].categoryId]?.iconKey ?? '',
                  hideAmounts: widget.hideAmounts,
                  onTap: () => widget.onOpenTransaction(ranking[i]),
                ),
              // 排得进前三的都列出来了，就不用再进一页。
              if (ranking.length > rankingPreviewCount)
                _MoreButton(onTap: widget.onOpenRanking),
            ],
          ),
        ),
      ],
    );
  }
}

/// 分类列表里的一行：颜色点、类别名、占比、金额。
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.index,
    required this.color,
    required this.name,
    required this.share,
    required this.amount,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final Color color;
  final String name;
  final String share;
  final String amount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return Semantics(
      button: true,
      label: '$name，占 $share，$amount',
      excludeSemantics: true,
      child: Material(
        key: Key('report-expense-category-$index'),
        color: selected ? AppTheme.primarySoft : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          // 行高 44：一行只有类别名、占比、金额，点的地方够大。
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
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
                      name,
                      key: Key('report-expense-category-$index-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyStyle(weight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    share,
                    key: Key('report-expense-category-$index-share'),
                    style: AppType.captionStyle(),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    amount,
                    key: Key('report-expense-category-$index-amount'),
                    style: AppType.amountStyle(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 排行卡片最下面的「查看更多」，整行都能点。
class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    final style = AppType.bodyStyle(
      color: AppTheme.primary,
      weight: FontWeight.w600,
    );
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        key: const Key('report-ranking-more'),
        onTap: onTap,
        borderRadius: radius,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('查看更多', style: style),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppTheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
