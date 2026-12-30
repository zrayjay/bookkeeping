import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_type.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/glass_segmented_tabs.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/period_bill.dart';

enum _BillScope { month, year }

class BillsPage extends ConsumerStatefulWidget {
  const BillsPage({super.key, this.onOpenMonth});

  final ValueChanged<DateTime>? onOpenMonth;

  @override
  ConsumerState<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends ConsumerState<BillsPage> {
  _BillScope _scope = _BillScope.month;

  @override
  Widget build(BuildContext context) {
    final monthly = ref.watch(monthlyBillsProvider);
    final annual = ref.watch(annualBillsProvider);
    final active = _scope == _BillScope.month ? monthly : annual;
    final missing = _scope == _BillScope.month
        ? !monthly.hasValue || !annual.hasValue
        : !annual.hasValue;
    final failed = _scope == _BillScope.month
        ? (monthly.hasError && !monthly.hasValue) ||
              (annual.hasError && !annual.hasValue)
        : annual.hasError && !annual.hasValue;

    if (failed) {
      return Scaffold(
        backgroundColor: AppTheme.canvas,
        appBar: AppBar(title: const Text('账单')),
        body: AppError(
          message: '${active.hasError ? active.error : annual.error}',
          onRetry: () {
            ref.invalidate(monthlyBillsProvider);
            ref.invalidate(annualBillsProvider);
          },
        ),
      );
    }
    if (missing) {
      return Scaffold(
        backgroundColor: AppTheme.canvas,
        appBar: AppBar(title: const Text('账单')),
        body: const BillsPageSkeleton(),
      );
    }

    final hideAmounts = ref.watch(privacyHiddenProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('账单'),
        actions: const [PrivacyToggleButton(key: Key('bills-privacy-toggle'))],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              children: [
                if (_scope == _BillScope.month) ...[
                  _YearPicker(
                    year: selectedMonth.year,
                    years: _pickerYears(
                      annual.requireValue.years.map((item) => item.year),
                      selectedMonth.year,
                    ),
                    onPicked: (year) {
                      ref
                          .read(selectedMonthProvider.notifier)
                          .setMonth(DateTime(year, selectedMonth.month));
                    },
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: GlassSegmentedTabs(
                    labels: const ['月账单', '年账单'],
                    selectedIndex: _scope == _BillScope.month ? 0 : 1,
                    height: 36,
                    onSelect: (index) {
                      setState(() {
                        _scope = index == 0
                            ? _BillScope.month
                            : _BillScope.year;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshScaffold(
              onRefresh: () async {
                ref.read(ledgerTickProvider.notifier).bump();
                try {
                  if (_scope == _BillScope.month) {
                    await ref.read(monthlyBillsProvider.future);
                  } else {
                    await ref.read(annualBillsProvider.future);
                  }
                } catch (_) {
                  rethrow;
                }
              },
              child: _scope == _BillScope.month
                  ? _MonthlyBillsView(
                      summary: monthly.requireValue,
                      hideAmounts: hideAmounts,
                      onOpenMonth: (month) {
                        final selected = DateTime(
                          monthly.requireValue.year,
                          month,
                        );
                        ref
                            .read(selectedMonthProvider.notifier)
                            .setMonth(selected);
                        widget.onOpenMonth?.call(selected);
                      },
                    )
                  : _AnnualBillsView(
                      summary: annual.requireValue,
                      hideAmounts: hideAmounts,
                      onOpenYear: (year) {
                        ref
                            .read(selectedMonthProvider.notifier)
                            .setMonth(DateTime(year, selectedMonth.month));
                        setState(() => _scope = _BillScope.month);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

List<int> _pickerYears(Iterable<int> visibleYears, int selectedYear) {
  final years = visibleYears.toSet();
  years.add(selectedYear);
  return years.toList()..sort((a, b) => b.compareTo(a));
}

class _YearPicker extends StatelessWidget {
  const _YearPicker({
    required this.year,
    required this.years,
    required this.onPicked,
  });

  final int year;
  final List<int> years;
  final ValueChanged<int> onPicked;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const Key('bills-year-picker'),
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showAppActionSheet<int>(
          context: context,
          title: '选择年份',
          items: [
            for (final item in years)
              AppActionSheetItem<int>(
                value: item,
                label: '$item',
                selected: item == year,
              ),
          ],
        );
        if (picked != null) onPicked(picked);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$year年',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const Icon(Icons.arrow_drop_down_rounded, color: AppTheme.ink),
          ],
        ),
      ),
    );
  }
}

class _MonthlyBillsView extends StatelessWidget {
  const _MonthlyBillsView({
    required this.summary,
    required this.hideAmounts,
    required this.onOpenMonth,
  });

  final MonthlyBillSummary summary;
  final bool hideAmounts;
  final ValueChanged<int> onOpenMonth;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        _BillSummaryCard(
          balanceLabel: '年结余',
          incomeLabel: '年收入',
          expenseLabel: '年支出',
          balance: summary.balance,
          income: summary.income,
          expense: summary.expense,
          hideAmounts: hideAmounts,
        ),
        const SizedBox(height: 18),
        const _BillTableHeader(
          periodLabel: '月份',
          incomeLabel: '月收入',
          expenseLabel: '月支出',
          balanceLabel: '月结余',
        ),
        for (final item in summary.months)
          _BillTableRow(
            periodLabel: '${item.month}月',
            income: item.income,
            expense: item.expense,
            hideAmounts: hideAmounts,
            onTap: () => onOpenMonth(item.month!),
          ),
      ],
    );
  }
}

class _AnnualBillsView extends StatelessWidget {
  const _AnnualBillsView({
    required this.summary,
    required this.hideAmounts,
    required this.onOpenYear,
  });

  final AnnualBillSummary summary;
  final bool hideAmounts;
  final ValueChanged<int> onOpenYear;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        _BillSummaryCard(
          balanceLabel: '总结余',
          incomeLabel: '总收入',
          expenseLabel: '总支出',
          balance: summary.balance,
          income: summary.income,
          expense: summary.expense,
          hideAmounts: hideAmounts,
        ),
        const SizedBox(height: 18),
        const _BillTableHeader(
          periodLabel: '年份',
          incomeLabel: '年收入',
          expenseLabel: '年支出',
          balanceLabel: '年结余',
        ),
        for (final item in summary.years)
          _BillTableRow(
            periodLabel: '${item.year}年',
            income: item.income,
            expense: item.expense,
            hideAmounts: hideAmounts,
            onTap: () => onOpenYear(item.year),
          ),
        const SizedBox(height: 18),
        Text(
          '年账单为自然年（1.1-12.31）',
          textAlign: TextAlign.center,
          style: AppType.captionStyle(),
        ),
      ],
    );
  }
}

class _BillSummaryCard extends StatelessWidget {
  const _BillSummaryCard({
    required this.balanceLabel,
    required this.incomeLabel,
    required this.expenseLabel,
    required this.balance,
    required this.income,
    required this.expense,
    required this.hideAmounts,
  });

  final String balanceLabel;
  final String incomeLabel;
  final String expenseLabel;
  final Money balance;
  final Money income;
  final Money expense;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            balanceLabel,
            style: AppType.captionStyle(color: AppTheme.secondary),
          ),
          const SizedBox(height: 6),
          Text(
            privacyYuan(balance, hidden: hideAmounts),
            style: AppType.displayStyle(
              color: balance.fen < 0 ? AppTheme.clay : AppTheme.ink,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  label: incomeLabel,
                  amount: privacyYuan(income, hidden: hideAmounts),
                  color: AppTheme.pine,
                ),
              ),
              Expanded(
                child: _SummaryMetric(
                  label: expenseLabel,
                  amount: privacyYuan(expense, hidden: hideAmounts),
                  color: AppTheme.ink,
                  alignEnd: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.amount,
    required this.color,
    this.alignEnd = false,
  });

  final String label;
  final String amount;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: alignEnd
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              amount,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BillTableHeader extends StatelessWidget {
  const _BillTableHeader({
    required this.periodLabel,
    required this.incomeLabel,
    required this.expenseLabel,
    required this.balanceLabel,
  });

  final String periodLabel;
  final String incomeLabel;
  final String expenseLabel;
  final String balanceLabel;

  @override
  Widget build(BuildContext context) {
    final style = AppType.captionStyle();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 28, 8),
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(periodLabel, maxLines: 1, style: style),
          ),
          Expanded(
            child: Text(incomeLabel, textAlign: TextAlign.right, style: style),
          ),
          Expanded(
            child: Text(expenseLabel, textAlign: TextAlign.right, style: style),
          ),
          Expanded(
            child: Text(balanceLabel, textAlign: TextAlign.right, style: style),
          ),
        ],
      ),
    );
  }
}

class _AmountCell extends StatelessWidget {
  const _AmountCell({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(text, maxLines: 1, textAlign: TextAlign.right, style: style),
    );
  }
}

class _BillTableRow extends StatelessWidget {
  const _BillTableRow({
    required this.periodLabel,
    required this.income,
    required this.expense,
    required this.hideAmounts,
    required this.onTap,
  });

  final String periodLabel;
  final Money income;
  final Money expense;
  final bool hideAmounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final balance = income - expense;
    const amountStyle = TextStyle(
      fontSize: 14,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.line)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 68,
                child: Text(
                  periodLabel,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: _AmountCell(
                  text: privacyYuan(income, hidden: hideAmounts),
                  style: amountStyle.copyWith(color: AppTheme.pine),
                ),
              ),
              Expanded(
                child: _AmountCell(
                  text: privacyYuan(expense, hidden: hideAmounts),
                  style: amountStyle,
                ),
              ),
              Expanded(
                child: _AmountCell(
                  text: privacyYuan(balance, hidden: hideAmounts),
                  style: amountStyle.copyWith(
                    fontWeight: FontWeight.w700,
                    color: balance.fen < 0 ? AppTheme.clay : AppTheme.ink,
                  ),
                ),
              ),
              const SizedBox(
                width: 24,
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
