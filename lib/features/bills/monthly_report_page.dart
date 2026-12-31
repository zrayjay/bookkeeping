import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/services/period_bill_calculator.dart';
import '../record/record_page.dart';
import 'expense_ranking_page.dart';
import 'widgets/report_expense_breakdown.dart';
import 'widgets/report_expense_compare.dart';
import 'widgets/report_expense_trend.dart';
import 'widgets/report_income.dart';
import 'widgets/report_overview.dart';

/// 某个月的账单详情，从账单页的「月账单」点进来。
class MonthlyReportPage extends ConsumerStatefulWidget {
  const MonthlyReportPage({super.key, required this.month});

  /// 要看的月份，只用到年月。
  final DateTime month;

  @override
  ConsumerState<MonthlyReportPage> createState() => _MonthlyReportPageState();
}

class _MonthlyReportPageState extends ConsumerState<MonthlyReportPage> {
  late DateTime _month = DateTime(widget.month.year, widget.month.month);

  /// ‹ › 换到上一个月（-1）或下一个月（+1）；到头时不动。
  ///
  /// 和分析页同一条规则：往前最多到第一笔账所在的月份，往后最多到本月。
  DateTime? _neighbour(
    int delta,
    List<LedgerTransaction> transactions,
    DateTime now,
  ) {
    return const PeriodBillCalculator().neighbourMonth(
      _month,
      delta,
      transactions: transactions,
      now: now,
    );
  }

  void _shiftMonth(int delta) {
    final target = _neighbour(
      delta,
      ref.read(transactionsProvider).value ?? const [],
      ref.read(clockProvider).now(),
    );
    if (target == null) return;
    setState(() => _month = target);
  }

  /// 点排行里的一笔，进去改这笔账，和首页一致。
  void _openTransaction(LedgerTransaction tx) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RecordPage(transaction: tx)),
    );
  }

  /// 进去看这个月完整的支出排行。
  void _openRanking() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExpenseRankingPage(month: _month),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final hideAmounts = ref.watch(privacyHiddenProvider);
    final now = ref.watch(clockProvider).now();
    final items = transactions.value ?? const <LedgerTransaction>[];

    final failed =
        (transactions.hasError && !transactions.hasValue) ||
        (categories.hasError && !categories.hasValue);
    final ready = transactions.hasValue && categories.hasValue;

    final Widget body;
    if (failed) {
      body = AppError(
        message:
            '${transactions.hasError ? transactions.error : categories.error}',
        onRetry: () {
          ref.invalidate(transactionsProvider);
          ref.invalidate(categoriesProvider);
        },
      );
    } else if (!ready) {
      body = const MonthlyReportPageSkeleton();
    } else {
      final report = ref.watch(monthlyReportProvider(_month));
      body = RefreshScaffold(
        onRefresh: () async {
          ref.invalidate(transactionsProvider);
          ref.invalidate(categoriesProvider);
          try {
            await Future.wait([
              ref.read(transactionsProvider.future),
              ref.read(categoriesProvider.future),
            ]);
          } catch (_) {
            rethrow;
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            ReportOverview(report: report, hideAmounts: hideAmounts),
            const SizedBox(height: 16),
            ReportExpenseBreakdown(
              report: report,
              categories: categories.requireValue,
              hideAmounts: hideAmounts,
              onOpenTransaction: _openTransaction,
              onOpenRanking: _openRanking,
            ),
            // 这个月一笔支出都没有时，趋势图没有什么可画的，整块不显示。
            if (report.peakDay != null) ...[
              const SizedBox(height: 16),
              ReportExpenseTrend(
                report: report,
                categories: categories.requireValue,
                hideAmounts: hideAmounts,
                onOpenTransaction: _openTransaction,
              ),
            ],
            const SizedBox(height: 16),
            ReportExpenseCompare(report: report, hideAmounts: hideAmounts),
            const SizedBox(height: 16),
            ReportIncome(report: report, hideAmounts: hideAmounts),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        centerTitle: true,
        title: _MonthStepperTitle(
          title: '${_month.year}年${_month.month}月账单',
          canStep: (
            previous: _neighbour(-1, items, now) != null,
            next: _neighbour(1, items, now) != null,
          ),
          onStep: _shiftMonth,
        ),
        actions: const [PrivacyToggleButton(key: Key('report-privacy-toggle'))],
      ),
      body: body,
    );
  }
}

/// 标题：‹ 2026年12月账单 ›。
class _MonthStepperTitle extends StatelessWidget {
  const _MonthStepperTitle({
    required this.title,
    required this.canStep,
    required this.onStep,
  });

  final String title;

  /// 两侧箭头能不能用，到头时置灰。
  final ({bool previous, bool next}) canStep;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepButton(
          key: const Key('report-step-prev'),
          tooltip: '上一个月',
          icon: Icons.chevron_left_rounded,
          enabled: canStep.previous,
          onTap: () => onStep(-1),
        ),
        const SizedBox(width: 2),
        // 窄屏上把标题缩小，不把箭头挤出屏幕。
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, maxLines: 1),
          ),
        ),
        const SizedBox(width: 2),
        _stepButton(
          key: const Key('report-step-next'),
          tooltip: '下一个月',
          icon: Icons.chevron_right_rounded,
          enabled: canStep.next,
          onTap: () => onStep(1),
        ),
      ],
    );
  }
}

/// 标题两侧的箭头，点区域 44pt；到头时置灰。
Widget _stepButton({
  required Key key,
  required String tooltip,
  required IconData icon,
  required bool enabled,
  required VoidCallback onTap,
}) {
  return IconButton(
    key: key,
    tooltip: tooltip,
    onPressed: enabled ? onTap : null,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    color: AppTheme.ink,
    disabledColor: AppTheme.muted.withValues(alpha: 0.32),
    icon: Icon(icon, size: 26),
  );
}
