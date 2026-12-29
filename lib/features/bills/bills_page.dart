import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_type.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';

class BillsPage extends ConsumerWidget {
  const BillsPage({super.key, this.onOpenMonth});

  final ValueChanged<DateTime>? onOpenMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final transactions = ref.watch(transactionsProvider);

    if (transactions.hasError && !transactions.hasValue) {
      return Scaffold(
        backgroundColor: AppTheme.canvas,
        appBar: AppBar(title: const Text('年度账单')),
        body: AppError(
          message: '${transactions.error}',
          onRetry: () => ref.invalidate(transactionsProvider),
        ),
      );
    }
    if (!transactions.hasValue) {
      return Scaffold(
        backgroundColor: AppTheme.canvas,
        appBar: AppBar(title: const Text('年度账单')),
        body: const BillsPageSkeleton(),
      );
    }

    final items = transactions.requireValue;
    final now = DateTime.now();
    final lastMonth = month.year == now.year ? now.month : 12;
    final yearItems = items.where((tx) {
      return tx.occurredAt.year == month.year &&
          tx.occurredAt.month <= lastMonth;
    }).toList();
    final yearIncome = _sum(yearItems, income: true);
    final yearExpense = _sum(yearItems, income: false);
    final yearBalance = yearIncome - yearExpense;
    final hideAmounts = ref.watch(privacyHiddenProvider);

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('年度账单'),
        actions: const [PrivacyToggleButton(key: Key('bills-privacy-toggle'))],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: () async {
                      final picked = await showAppActionSheet<int>(
                        context: context,
                        title: '选择年份',
                        items: [
                          for (var year = now.year; year >= 2020; year--)
                            AppActionSheetItem<int>(
                              value: year,
                              label: '$year',
                              selected: year == month.year,
                            ),
                        ],
                      );
                      if (picked != null) {
                        ref
                            .read(selectedMonthProvider.notifier)
                            .setMonth(DateTime(picked, month.month));
                      }
                    },
                    child: Text(
                      '${month.year}年',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '年结余',
                    style: TextStyle(color: AppTheme.secondary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    privacyYuan(yearBalance, hidden: hideAmounts),
                    style: AppType.displayStyle(
                      color: yearBalance.fen < 0 ? AppTheme.clay : AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '收入  ${privacyYuan(yearIncome, hidden: hideAmounts)}',
                          style: const TextStyle(
                            color: AppTheme.pine,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '支出  ${privacyYuan(yearExpense, hidden: hideAmounts)}',
                          style: const TextStyle(
                            color: AppTheme.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshScaffold(
              onRefresh: () async {
                ref.invalidate(transactionsProvider);
                try {
                  await ref.read(transactionsProvider.future);
                } catch (_) {
                  rethrow;
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  for (var m = lastMonth; m >= 1; m--)
                    _MonthBillRow(
                      month: m,
                      income: _sum(
                        yearItems
                            .where((tx) => tx.occurredAt.month == m)
                            .toList(),
                        income: true,
                      ),
                      expense: _sum(
                        yearItems
                            .where((tx) => tx.occurredAt.month == m)
                            .toList(),
                        income: false,
                      ),
                      hideAmounts: hideAmounts,
                      onTap: () {
                        final selected = DateTime(month.year, m);
                        ref
                            .read(selectedMonthProvider.notifier)
                            .setMonth(selected);
                        onOpenMonth?.call(selected);
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Money _sum(List<LedgerTransaction> items, {required bool income}) {
    var fen = 0;
    for (final tx in items) {
      if (income) {
        if (tx.type == TransactionType.income) fen += tx.amount.fen;
      } else if (tx.type == TransactionType.expense) {
        fen += tx.amount.fen;
      } else if (tx.type == TransactionType.refund) {
        fen -= tx.amount.fen;
      }
    }
    return Money.fromFen(fen);
  }
}

class _MonthBillRow extends StatelessWidget {
  const _MonthBillRow({
    required this.month,
    required this.income,
    required this.expense,
    required this.hideAmounts,
    required this.onTap,
  });

  final int month;
  final Money income;
  final Money expense;
  final bool hideAmounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final balance = income - expense;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    '$month月',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    privacyYuan(income, hidden: hideAmounts),
                    style: const TextStyle(
                      color: AppTheme.pine,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    privacyYuan(expense, hidden: hideAmounts),
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  privacyYuan(balance, hidden: hideAmounts),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: balance.fen < 0 ? AppTheme.clay : AppTheme.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
