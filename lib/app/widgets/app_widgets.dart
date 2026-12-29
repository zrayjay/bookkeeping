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

class LedgerRow extends StatefulWidget {
  const LedgerRow({
    super.key,
    required this.transaction,
    required this.categoryName,
    this.categoryIconKey = '',
    this.onTap,
    this.onLongPress,
    this.onDelete,
    this.selecting = false,
    this.selected = false,
  });

  final LedgerTransaction transaction;
  final String categoryName;
  final String categoryIconKey;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDelete;
  final bool selecting;
  final bool selected;

  @override
  State<LedgerRow> createState() => _LedgerRowState();
}

class _LedgerRowState extends State<LedgerRow> {
  static const _actionWidth = 76.0;
  double _offset = 0;

  bool get _open => _offset <= -_actionWidth + 0.5;

  void _close() {
    if (_offset == 0) return;
    setState(() => _offset = 0);
  }

  void _handleTap() {
    if (widget.selecting) {
      widget.onTap?.call();
      return;
    }
    if (_open) {
      _close();
      return;
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final visual = categoryVisual(
      widget.transaction.categoryId,
      iconKey: widget.categoryIconKey,
    );
    final income = widget.transaction.type == TransactionType.income;
    final refund = widget.transaction.type == TransactionType.refund;
    final transfer = widget.transaction.type == TransactionType.transfer;
    final title = widget.transaction.merchant.trim().isNotEmpty
        ? widget.transaction.merchant
        : (widget.transaction.note.trim().isNotEmpty
              ? widget.transaction.note
              : widget.categoryName);
    final amountPrefix = income || refund ? '+' : (transfer ? '' : '−');
    final row = Material(
      color: AppTheme.surface,
      child: InkWell(
        onTap: _handleTap,
        onLongPress: widget.onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              if (widget.selecting) ...[
                Icon(
                  widget.selected
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: widget.selected ? AppTheme.primary : AppTheme.muted,
                ),
                const SizedBox(width: 10),
              ],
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
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      transfer ? '转账' : widget.categoryName,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$amountPrefix${widget.transaction.amount.formatYuan(withSymbol: false)}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: income || refund
                      ? AppTheme.income
                      : (transfer ? AppTheme.secondary : AppTheme.ink),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.selecting || widget.onDelete == null) return row;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        children: [
          if (_offset < 0)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: _actionWidth,
                  child: Material(
                    color: AppTheme.expense,
                    child: InkWell(
                      onTap: () {
                        _close();
                        widget.onDelete!();
                      },
                      child: const Center(
                        child: Text(
                          '删除',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          GestureDetector(
            onHorizontalDragUpdate: (details) {
              setState(() {
                _offset = (_offset + details.delta.dx).clamp(-_actionWidth, 0);
              });
            },
            onHorizontalDragEnd: (details) {
              final shouldOpen =
                  _offset < -_actionWidth / 2 ||
                  (details.primaryVelocity ?? 0) < -240;
              setState(() => _offset = shouldOpen ? -_actionWidth : 0);
            },
            child: Transform.translate(offset: Offset(_offset, 0), child: row),
          ),
        ],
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
    _yearController = FixedExtentScrollController(
      initialItem: _year - _monthPickerMinYear,
    );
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
        onPressed: () => Navigator.pop(
          context,
          DateTime(_year, _month > _maxMonth ? _maxMonth : _month),
        ),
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
                              fontWeight: _year == year
                                  ? FontWeight.w600
                                  : FontWeight.w500,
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
                              fontWeight: _month == month
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _month == month
                                  ? colors.ink
                                  : colors.muted,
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

DateTime clampSelectableDate(
  DateTime value, {
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final date = DateTime(value.year, value.month, value.day);
  final first = DateTime(firstDate.year, firstDate.month, firstDate.day);
  final last = DateTime(lastDate.year, lastDate.month, lastDate.day);
  if (date.isBefore(first)) return first;
  if (date.isAfter(last)) return last;
  return date;
}

Future<DateTime?> showDatePickerSheet(
  BuildContext context, {
  required DateTime current,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showAppBottomSheet<DateTime>(
    context: context,
    builder: (context) => _DatePickerSheet(
      current: current,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class DateRangeSelection {
  const DateRangeSelection({required this.from, required this.to});

  final DateTime from;
  final DateTime to;
}

Future<DateRangeSelection?> showDateRangePickerSheet(
  BuildContext context, {
  required DateTime from,
  required DateTime to,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showAppBottomSheet<DateRangeSelection>(
    context: context,
    builder: (context) => _DateRangePickerSheet(
      from: from,
      to: to,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class _DatePickerSheet extends StatefulWidget {
  const _DatePickerSheet({
    required this.current,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime current;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_DatePickerSheet> createState() => _DatePickerSheetState();
}

class _DatePickerSheetState extends State<_DatePickerSheet> {
  late final DateTime _first;
  late final DateTime _last;
  late int _year;
  late int _month;
  late int _day;
  late final FixedExtentScrollController _yearController;
  late final FixedExtentScrollController _monthController;
  late final FixedExtentScrollController _dayController;

  int get _yearCount => _last.year - _first.year + 1;
  int get _minMonth => _year == _first.year ? _first.month : 1;
  int get _maxMonth => _year == _last.year ? _last.month : 12;
  int get _minDay =>
      _year == _first.year && _month == _first.month ? _first.day : 1;
  int get _maxDay {
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    if (_year == _last.year && _month == _last.month) {
      return _last.day < daysInMonth ? _last.day : daysInMonth;
    }
    return daysInMonth;
  }

  @override
  void initState() {
    super.initState();
    _first = DateTime(
      widget.firstDate.year,
      widget.firstDate.month,
      widget.firstDate.day,
    );
    _last = DateTime(
      widget.lastDate.year,
      widget.lastDate.month,
      widget.lastDate.day,
    );
    final initial = clampSelectableDate(
      widget.current,
      firstDate: _first,
      lastDate: _last,
    );
    _year = initial.year;
    _month = initial.month;
    _day = initial.day;
    _yearController = FixedExtentScrollController(
      initialItem: _year - _first.year,
    );
    _monthController = FixedExtentScrollController(
      initialItem: _month - _minMonth,
    );
    _dayController = FixedExtentScrollController(initialItem: _day - _minDay);
  }

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  void _syncMonthWheel() {
    if (!_monthController.hasClients) return;
    _monthController.jumpToItem(
      (_month - _minMonth).clamp(0, _maxMonth - _minMonth),
    );
  }

  void _syncDayWheel() {
    if (!_dayController.hasClients) return;
    _dayController.jumpToItem((_day - _minDay).clamp(0, _maxDay - _minDay));
  }

  void _selectYear(int index) {
    final nextYear = _first.year + index;
    setState(() {
      _year = nextYear;
      if (_month < _minMonth) _month = _minMonth;
      if (_month > _maxMonth) _month = _maxMonth;
      if (_day < _minDay) _day = _minDay;
      if (_day > _maxDay) _day = _maxDay;
    });
    _syncMonthWheel();
    _syncDayWheel();
  }

  void _selectMonth(int index) {
    setState(() {
      _month = _minMonth + index;
      if (_day < _minDay) _day = _minDay;
      if (_day > _maxDay) _day = _maxDay;
    });
    _syncDayWheel();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return AppSheetScaffold(
      title: '选择日期',
      leading: AppSheetTextButton(
        label: '取消',
        onPressed: () => Navigator.pop(context),
      ),
      trailing: AppSheetTextButton(
        label: '确定',
        emphasized: true,
        onPressed: () => Navigator.pop(context, DateTime(_year, _month, _day)),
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
                _DateWheel(
                  controller: _yearController,
                  count: _yearCount,
                  selected: _year,
                  labelOf: (index) => '${_first.year + index}',
                  onSelected: _selectYear,
                ),
                _DateWheel(
                  controller: _monthController,
                  count: _maxMonth - _minMonth + 1,
                  selected: _month,
                  labelOf: (index) => '${_minMonth + index}',
                  onSelected: _selectMonth,
                ),
                _DateWheel(
                  controller: _dayController,
                  count: _maxDay - _minDay + 1,
                  selected: _day,
                  labelOf: (index) => '${_minDay + index}',
                  onSelected: (index) => setState(() => _day = _minDay + index),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DateRangePickerSheet extends StatefulWidget {
  const _DateRangePickerSheet({
    required this.from,
    required this.to,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime from;
  final DateTime to;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_DateRangePickerSheet> createState() => _DateRangePickerSheetState();
}

class _DateRangePickerSheetState extends State<_DateRangePickerSheet> {
  late final DateTime _first;
  late final DateTime _last;
  late DateTime _from;
  late DateTime _to;
  bool _editingFrom = true;
  late int _year;
  late int _month;
  late int _day;
  late final FixedExtentScrollController _yearController;
  late final FixedExtentScrollController _monthController;
  late final FixedExtentScrollController _dayController;

  DateTime get _active => _editingFrom ? _from : _to;

  int get _yearCount => _last.year - _first.year + 1;
  int get _minMonth => _year == _first.year ? _first.month : 1;
  int get _maxMonth => _year == _last.year ? _last.month : 12;
  int get _minDay =>
      _year == _first.year && _month == _first.month ? _first.day : 1;
  int get _maxDay {
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    if (_year == _last.year && _month == _last.month) {
      return _last.day < daysInMonth ? _last.day : daysInMonth;
    }
    return daysInMonth;
  }

  @override
  void initState() {
    super.initState();
    _first = DateTime(
      widget.firstDate.year,
      widget.firstDate.month,
      widget.firstDate.day,
    );
    _last = DateTime(
      widget.lastDate.year,
      widget.lastDate.month,
      widget.lastDate.day,
    );
    _from = clampSelectableDate(widget.from, firstDate: _first, lastDate: _last);
    _to = clampSelectableDate(widget.to, firstDate: _first, lastDate: _last);
    _year = _from.year;
    _month = _from.month;
    _day = _from.day;
    _yearController = FixedExtentScrollController(
      initialItem: _year - _first.year,
    );
    _monthController = FixedExtentScrollController(
      initialItem: _month - _minMonth,
    );
    _dayController = FixedExtentScrollController(initialItem: _day - _minDay);
  }

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  void _commitWheels() {
    final date = DateTime(_year, _month, _day);
    if (_editingFrom) {
      _from = date;
    } else {
      _to = date;
    }
  }

  void _syncMonthWheel() {
    if (!_monthController.hasClients) return;
    _monthController.jumpToItem(
      (_month - _minMonth).clamp(0, _maxMonth - _minMonth),
    );
  }

  void _syncDayWheel() {
    if (!_dayController.hasClients) return;
    _dayController.jumpToItem((_day - _minDay).clamp(0, _maxDay - _minDay));
  }

  void _syncYearWheel() {
    if (!_yearController.hasClients) return;
    _yearController.jumpToItem(_year - _first.year);
  }

  void _loadDate(DateTime date) {
    final next = clampSelectableDate(date, firstDate: _first, lastDate: _last);
    setState(() {
      _year = next.year;
      _month = next.month;
      _day = next.day;
    });
    _syncYearWheel();
    _syncMonthWheel();
    _syncDayWheel();
  }

  void _switchSide(bool editingFrom) {
    if (_editingFrom == editingFrom) return;
    _commitWheels();
    setState(() => _editingFrom = editingFrom);
    _loadDate(_active);
  }

  void _selectYear(int index) {
    final nextYear = _first.year + index;
    setState(() {
      _year = nextYear;
      if (_month < _minMonth) _month = _minMonth;
      if (_month > _maxMonth) _month = _maxMonth;
      if (_day < _minDay) _day = _minDay;
      if (_day > _maxDay) _day = _maxDay;
    });
    _syncMonthWheel();
    _syncDayWheel();
  }

  void _selectMonth(int index) {
    setState(() {
      _month = _minMonth + index;
      if (_day < _minDay) _day = _minDay;
      if (_day > _maxDay) _day = _maxDay;
    });
    _syncDayWheel();
  }

  void _confirm() {
    _commitWheels();
    var from = _from;
    var to = _to;
    if (from.isAfter(to)) {
      final swapped = from;
      from = to;
      to = swapped;
    }
    Navigator.pop(context, DateRangeSelection(from: from, to: to));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return AppSheetScaffold(
      title: '选择日期范围',
      leading: AppSheetTextButton(
        label: '取消',
        onPressed: () => Navigator.pop(context),
      ),
      trailing: AppSheetTextButton(
        label: '确定',
        emphasized: true,
        onPressed: _confirm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _RangeSideChip(
                  label: '开始',
                  value: DateFormat('yyyy-MM-dd').format(_editingFrom ? DateTime(_year, _month, _day) : _from),
                  selected: _editingFrom,
                  onTap: () => _switchSide(true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _RangeSideChip(
                  label: '结束',
                  value: DateFormat('yyyy-MM-dd').format(_editingFrom ? _to : DateTime(_year, _month, _day)),
                  selected: !_editingFrom,
                  onTap: () => _switchSide(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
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
                    _DateWheel(
                      controller: _yearController,
                      count: _yearCount,
                      selected: _year,
                      labelOf: (index) => '${_first.year + index}',
                      onSelected: _selectYear,
                    ),
                    _DateWheel(
                      controller: _monthController,
                      count: _maxMonth - _minMonth + 1,
                      selected: _month,
                      labelOf: (index) => '${_minMonth + index}',
                      onSelected: _selectMonth,
                    ),
                    _DateWheel(
                      controller: _dayController,
                      count: _maxDay - _minDay + 1,
                      selected: _day,
                      labelOf: (index) => '${_minDay + index}',
                      onSelected: (index) => setState(() => _day = _minDay + index),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeSideChip extends StatelessWidget {
  const _RangeSideChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.primarySoft : AppTheme.chip,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppTheme.primary : AppTheme.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppTheme.ink : AppTheme.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateWheel extends StatelessWidget {
  const _DateWheel({
    required this.controller,
    required this.count,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final FixedExtentScrollController controller;
  final int count;
  final int selected;
  final String Function(int index) labelOf;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return Expanded(
      child: ListWheelScrollView.useDelegate(
        itemExtent: 42,
        perspective: 0.002,
        diameterRatio: 1.4,
        controller: controller,
        onSelectedItemChanged: onSelected,
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: count,
          builder: (context, index) {
            final label = labelOf(index);
            final active = label == '$selected';
            return Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: active ? 22 : 16,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? colors.ink : colors.muted,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
