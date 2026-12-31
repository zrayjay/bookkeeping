import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_type.dart';
import '../../../app/widgets/ledger_charts.dart';
import '../../../core/money/privacy_money.dart';
import '../../../domain/ledger/entities/period_bill.dart';

/// 近几个月的柱子，一个月一根。金额被退款冲成负数时按 0 画，数字在上面照实显示。
List<ChartBar> monthBars(List<PeriodBill> months, {required bool income}) {
  return [
    for (final month in months)
      ChartBar(
        label: monthBarLabel(month, months),
        value: math.max((income ? month.income : month.expense).fen, 0),
      ),
  ];
}

/// 横轴上月份的写法：都是同一年时写「9月」；跨年时第一根和换年的那一根带上年份
/// （「2026年12月」「2027年1月」）。
String monthBarLabel(PeriodBill month, List<PeriodBill> months) {
  final name = '${month.month}月';
  if (months.first.year == months.last.year) return name;
  final previous = months.indexOf(month) > 0
      ? months[months.indexOf(month) - 1]
      : null;
  return previous?.year == month.year ? name : '${month.year}年$name';
}

/// 近几个月的柱形图：最后一个月（本月）用实色，点别的月份看它的金额。
class ReportMonthBars extends StatefulWidget {
  const ReportMonthBars({
    super.key,
    required this.months,
    required this.income,
    required this.color,
    required this.hideAmounts,
    required this.id,
  });

  /// 从旧到新，最后一个是本月。
  final List<PeriodBill> months;

  /// 画收入还是支出。
  final bool income;
  final Color color;

  /// 隐私模式：金额打码。
  final bool hideAmounts;

  /// 这一块里几个文字的 key 前缀。
  final String id;

  @override
  State<ReportMonthBars> createState() => _ReportMonthBarsState();
}

class _ReportMonthBarsState extends State<ReportMonthBars> {
  /// 正在看的月份；null 表示看的是本月。点本月就回到 null。
  int? _peek;

  @override
  void didUpdateWidget(covariant ReportMonthBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换了一个月，数据是重新算的，上次看的月份就不作数了。
    if (!identical(widget.months, oldWidget.months)) _peek = null;
  }

  @override
  Widget build(BuildContext context) {
    final months = widget.months;
    if (months.isEmpty) return const SizedBox.shrink();
    final current = months.length - 1;
    final shown = _peek ?? current;
    final amount = widget.income ? months[shown].income : months[shown].expense;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '${months[shown].year}年${months[shown].month}月',
              key: Key('${widget.id}-month'),
              style: AppType.bodyStyle(weight: FontWeight.w800),
            ),
            const Spacer(),
            Text(
              privacyYuan(amount, hidden: widget.hideAmounts),
              key: Key('${widget.id}-amount'),
              style: AppType.amountStyle(),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 150,
          child: BarChart(
            key: Key('${widget.id}-bars'),
            bars: monthBars(months, income: widget.income),
            highlightIndex: current,
            selectedIndex: shown,
            color: widget.color,
            hideAmounts: widget.hideAmounts,
            onSelect: (index) =>
                setState(() => _peek = index == current ? null : index),
          ),
        ),
      ],
    );
  }
}
