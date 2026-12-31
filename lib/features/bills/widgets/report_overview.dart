import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../core/money/privacy_money.dart';
import '../../../core/money/share_percent.dart';
import '../../../domain/ledger/entities/monthly_report.dart';

/// 板块一：本月结余、收入和支出的统计条、上月结余。
class ReportOverview extends StatelessWidget {
  const ReportOverview({
    super.key,
    required this.report,
    required this.hideAmounts,
  });

  final MonthlyReport report;

  /// 隐私模式：金额打码，占比照常显示。
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final balance = report.balance;
    final previous = report.previousBalance;
    // 支出被退款冲成负数时，统计条里按 0 画，金额照实显示。
    final income = math.max(report.income.fen, 0);
    final expense = math.max(report.expense.fen, 0);

    return Container(
      key: const Key('report-overview'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('本月结余', style: AppType.captionStyle(color: AppTheme.secondary)),
          const SizedBox(height: 6),
          Text(
            privacyYuan(balance, hidden: hideAmounts),
            key: const Key('report-balance'),
            maxLines: 1,
            style: AppType.displayStyle(
              color: balance.isNegative ? AppTheme.clay : AppTheme.ink,
            ),
          ),
          const SizedBox(height: 18),
          ReportStatBar(
            parts: [
              ReportStatPart(color: AppTheme.income, fen: income, label: '收入'),
              ReportStatPart(
                color: AppTheme.expense,
                fen: expense,
                label: '支出',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatLegend(
                  color: AppTheme.income,
                  label: '收入',
                  share: sharePercent(income, income + expense),
                  shareKey: const Key('report-income-share'),
                  amount: privacyYuan(report.income, hidden: hideAmounts),
                  amountKey: const Key('report-income-amount'),
                ),
              ),
              Expanded(
                child: _StatLegend(
                  color: AppTheme.expense,
                  label: '支出',
                  share: sharePercent(expense, income + expense),
                  shareKey: const Key('report-expense-share'),
                  amount: privacyYuan(report.expense, hidden: hideAmounts),
                  amountKey: const Key('report-expense-amount'),
                  alignEnd: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('上月结余', style: AppType.bodyStyle(color: AppTheme.secondary)),
              const Spacer(),
              Text(
                privacyYuan(previous, hidden: hideAmounts),
                key: const Key('report-previous-balance'),
                style: AppType.amountStyle(
                  color: previous.isNegative ? AppTheme.clay : AppTheme.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 统计条下面的说明：颜色点、名称、占比，下一行是金额。
class _StatLegend extends StatelessWidget {
  const _StatLegend({
    required this.color,
    required this.label,
    required this.share,
    required this.shareKey,
    required this.amount,
    required this.amountKey,
    this.alignEnd = false,
  });

  final Color color;
  final String label;
  final String share;
  final Key shareKey;
  final String amount;
  final Key amountKey;

  /// 靠右排：右半边的段落和它上面的那一段对齐。
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppType.bodyStyle(
                  color: AppTheme.secondary,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  share,
                  key: shareKey,
                  maxLines: 1,
                  style: AppType.captionStyle(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            amount,
            key: amountKey,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: AppType.metricStyle(),
          ),
        ],
      ),
    );
  }
}

/// 统计条里的一段。
class ReportStatPart {
  const ReportStatPart({
    required this.color,
    required this.fen,
    this.label = '',
  });

  final Color color;

  /// 这一段的金额（分）。小于等于 0 的段不画。
  final int fen;

  /// 这一段的名字，只给读屏用。
  final String label;
}

/// 一条分成几段的统计条：宽度按各段的金额比例分，没有金额时不画。
class ReportStatBar extends StatelessWidget {
  const ReportStatBar({super.key, required this.parts});

  final List<ReportStatPart> parts;

  static const _height = 8.0;

  /// 段与段之间留一条底色的缝，不用描边来分开。
  static const _gap = 2.0;

  /// 占比再小也画出这么宽，看得出这里还有一段。
  static const _minWidth = 3.0;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final part in parts)
        if (part.fen > 0) part,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final segments = _segments(parts, constraints.maxWidth);
        return Semantics(
          key: const Key('report-stat-bar'),
          // 读屏听不出颜色和宽度，把每一段的占比念出来。
          label: _semanticsLabel(shown),
          excludeSemantics: true,
          child: Container(
            height: _height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppTheme.chip,
              borderRadius: BorderRadius.circular(99),
            ),
            // 段要撑满整条的高度；默认的居中会让段的高度是 0。
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 编号跟着 [parts] 里的顺序走：没画出来的段也占号，
                // 所以「第 0 段」始终是收入，「第 1 段」始终是支出。
                for (var i = 0; i < segments.length; i++) ...[
                  if (i > 0)
                    const SizedBox(
                      width: _gap,
                      child: ColoredBox(color: AppTheme.surface),
                    ),
                  SizedBox(
                    key: Key('report-stat-segment-${segments[i].index}'),
                    width: segments[i].width,
                    child: ColoredBox(color: parts[segments[i].index].color),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  String _semanticsLabel(List<ReportStatPart> shown) {
    final total = shown.fold<int>(0, (sum, part) => sum + part.fen);
    return [
      for (final part in shown)
        if (part.label.isNotEmpty)
          '${part.label}占 ${sharePercent(part.fen, total)}',
    ].join('，');
  }

  /// 要画的每一段在 [parts] 里的位置和宽度；宽度加起来正好是整条的宽度。
  List<({int index, double width})> _segments(
    List<ReportStatPart> parts,
    double trackWidth,
  ) {
    final indexes = [
      for (var i = 0; i < parts.length; i++)
        if (parts[i].fen > 0) i,
    ];
    if (indexes.isEmpty) return const [];
    final usable = trackWidth - _gap * (indexes.length - 1);
    if (usable <= 0) {
      return [for (final index in indexes) (index: index, width: 0.0)];
    }
    final total = indexes.fold<int>(0, (sum, i) => sum + parts[i].fen);
    final widths = [
      for (final index in indexes)
        math.max(_minWidth, usable * parts[index].fen / total),
    ];
    // 最窄的几段多占的宽度从最宽的一段里扣，整条的宽度不变。
    var widest = 0;
    for (var i = 0; i < widths.length; i++) {
      if (widths[i] > widths[widest]) widest = i;
    }
    var rest = 0.0;
    for (var i = 0; i < widths.length; i++) {
      if (i != widest) rest += widths[i];
    }
    widths[widest] = math.max(0.0, usable - rest);
    return [
      for (var i = 0; i < indexes.length; i++)
        (index: indexes[i], width: widths[i]),
    ];
  }
}
