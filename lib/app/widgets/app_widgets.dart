import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/empty/app_empty.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../theme/app_overlay_colors.dart';
import '../theme/app_theme.dart';
import '../theme/category_visuals.dart';
import 'app_overlays.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return AppEmpty(icon: icon, title: title, message: message);
  }
}

class LedgerRow extends StatelessWidget {
  const LedgerRow({
    super.key,
    required this.transaction,
    required this.categoryName,
    this.onTap,
    this.onLongPress,
  });

  final LedgerTransaction transaction;
  final String categoryName;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final visual = categoryVisual(transaction.categoryId);
    final income = transaction.type == TransactionType.income;
    final refund = transaction.type == TransactionType.refund;
    final transfer = transaction.type == TransactionType.transfer;
    final title = transaction.merchant.trim().isNotEmpty
        ? transaction.merchant
        : (transaction.note.trim().isNotEmpty ? transaction.note : categoryName);
    final amountPrefix = income || refund ? '+' : (transfer ? '' : '−');
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: visual.tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(visual.icon, color: visual.tint, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    transfer ? '转账' : categoryName,
                    style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
            Text(
              '$amountPrefix${transaction.amount.formatYuan(withSymbol: false)}',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: income || refund ? AppTheme.income : (transfer ? AppTheme.secondary : AppTheme.ink),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String dayHeaderLabel(DateTime day) {
  const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return '${DateFormat('d').format(day)}  ${weekdays[day.weekday - 1]}';
}

int signedExpenseFen(LedgerTransaction tx) {
  if (tx.type == TransactionType.expense) return tx.amount.fen;
  if (tx.type == TransactionType.refund) return -tx.amount.fen;
  return 0;
}

const _monthPickerMinYear = 2020;

DateTime clampSelectableMonth(DateTime value, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final current = DateTime(today.year, today.month);
  final earliest = DateTime(_monthPickerMinYear, 1);
  final month = DateTime(value.year, value.month);
  if (month.isBefore(earliest)) return earliest;
  if (month.isAfter(current)) return current;
  return month;
}

Future<DateTime?> showMonthPickerSheet(BuildContext context, DateTime current) {
  return showAppBottomSheet<DateTime>(
    context: context,
    builder: (context) => _MonthPickerSheet(current: current),
  );
}

class _MonthPickerSheet extends StatefulWidget {
  const _MonthPickerSheet({required this.current});

  final DateTime current;

  @override
  State<_MonthPickerSheet> createState() => _MonthPickerSheetState();
}

class _MonthPickerSheetState extends State<_MonthPickerSheet> {
  late final DateTime _now;
  late int _year;
  late int _month;
  late final FixedExtentScrollController _yearController;
  late final FixedExtentScrollController _monthController;

  int get _maxYear => _now.year;
  int get _yearCount => _maxYear - _monthPickerMinYear + 1;
  int get _maxMonth => _year == _now.year ? _now.month : 12;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    final initial = clampSelectableMonth(widget.current, now: _now);
    _year = initial.year;
    _month = initial.month;
    _yearController = FixedExtentScrollController(initialItem: _year - _monthPickerMinYear);
    _monthController = FixedExtentScrollController(initialItem: _month - 1);
  }

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    super.dispose();
  }

  void _selectYear(int index) {
    final nextYear = _monthPickerMinYear + index;
    final maxMonth = nextYear == _now.year ? _now.month : 12;
    var nextMonth = _month;
    if (nextMonth > maxMonth) {
      nextMonth = maxMonth;
      if (_monthController.hasClients) {
        _monthController.jumpToItem(nextMonth - 1);
      }
    }
    setState(() {
      _year = nextYear;
      _month = nextMonth;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return AppSheetScaffold(
      title: '选择月份',
      leading: AppSheetTextButton(
        label: '取消',
        onPressed: () => Navigator.pop(context),
      ),
      trailing: AppSheetTextButton(
        label: '确定',
        emphasized: true,
        onPressed: () => Navigator.pop(context, DateTime(_year, _month > _maxMonth ? _maxMonth : _month)),
      ),
      child: SizedBox(
        height: 220,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 42,
              decoration: BoxDecoration(
                color: colors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: ListWheelScrollView.useDelegate(
                    itemExtent: 42,
                    perspective: 0.002,
                    diameterRatio: 1.4,
                    controller: _yearController,
                    onSelectedItemChanged: _selectYear,
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: _yearCount,
                      builder: (context, index) {
                        final year = _monthPickerMinYear + index;
                        return Center(
                          child: Text(
                            '$year',
                            style: TextStyle(
                              fontSize: _year == year ? 22 : 16,
                              fontWeight: _year == year ? FontWeight.w600 : FontWeight.w500,
                              color: _year == year ? colors.ink : colors.muted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Expanded(
                  child: ListWheelScrollView.useDelegate(
                    itemExtent: 42,
                    perspective: 0.002,
                    diameterRatio: 1.4,
                    controller: _monthController,
                    onSelectedItemChanged: (index) {
                      final next = index + 1;
                      if (next > _maxMonth) return;
                      setState(() => _month = next);
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: _maxMonth,
                      builder: (context, index) {
                        final month = index + 1;
                        return Center(
                          child: Text(
                            '$month',
                            style: TextStyle(
                              fontSize: _month == month ? 22 : 16,
                              fontWeight: _month == month ? FontWeight.w600 : FontWeight.w500,
                              color: _month == month ? colors.ink : colors.muted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
