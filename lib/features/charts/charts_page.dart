import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_type.dart';
import '../../app/theme/category_visuals.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_widgets.dart';
import '../../app/widgets/glass_segmented_tabs.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/entities/transaction_query.dart';

enum _ChartRange { week, month, year }

class ChartsPage extends ConsumerStatefulWidget {
  const ChartsPage({super.key, this.onOpenMonth});

  final ValueChanged<DateTime>? onOpenMonth;

  @override
  ConsumerState<ChartsPage> createState() => _ChartsPageState();
}

class _ChartsPageState extends ConsumerState<ChartsPage> {
  TransactionType _type = TransactionType.expense;
  _ChartRange _range = _ChartRange.year;
  int? _selectedIndex;
  int? _selectedRankIndex;
  String? _categoryId;
  String? _accountId;
  int? _appliedLaunchToken;

  @override
  Widget build(BuildContext context) {
    ref.listen<AnalysisLaunch?>(analysisLaunchProvider, (previous, next) {
      if (next == null || next.token == _appliedLaunchToken) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyLaunch(next);
      });
    });
    final pendingLaunch = ref.watch(analysisLaunchProvider);
    if (pendingLaunch != null && pendingLaunch.token != _appliedLaunchToken) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyLaunch(pendingLaunch);
      });
    }

    final month = ref.watch(selectedMonthProvider);
    final hideAmounts = ref.watch(privacyHiddenProvider);
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final accounts = ref.watch(accountsProvider);

    if (transactions.hasError && !transactions.hasValue) {
      return AppError(
        message: '${transactions.error}',
        onRetry: () => ref.invalidate(transactionsProvider),
      );
    }

    final items = transactions.value;
    final loading = items == null;
    final scoped = loading
        ? <LedgerTransaction>[]
        : _scope(items, month, _range);
    final series = _series(scoped, month, _range, _type);
    final total = series.fold<int>(0, (sum, point) => sum + point.value);
    final ranking = _rank(scoped, categories.value ?? <Category>[], _type);
    final rankTotal = ranking.fold<int>(
      0,
      (sum, item) => sum + item.amount.fen,
    );
    final average = series.isEmpty ? 0 : (total / series.length).round();
    final selectedIndex = _resolvedIndex(series);
    final selected = series.isEmpty ? null : series[selectedIndex];
    final selectedRankIndex = _resolvedRankIndex(ranking);
    final selectedRank = ranking.isEmpty ? null : ranking[selectedRankIndex];

    return ColoredBox(
      color: AppTheme.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(context).top + 12,
              20,
              8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('分析', style: AppType.pageStyle())),
                    const PrivacyToggleButton(
                      key: Key('analysis-privacy-toggle'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '看清这段时间钱花在哪',
                  style: AppType.bodyStyle(color: AppTheme.secondary),
                ),
                const SizedBox(height: 16),
                GlassSegmentedTabs(
                  labels: const ['支出', '收入'],
                  selectedIndex: _type == TransactionType.expense ? 0 : 1,
                  height: 42,
                  onSelect: (index) => setState(() {
                    _type = index == 0
                        ? TransactionType.expense
                        : TransactionType.income;
                    _categoryId = null;
                    _selectedIndex = null;
                    _selectedRankIndex = null;
                  }),
                ),
                const SizedBox(height: 10),
                GlassSegmentedTabs(
                  labels: const ['周', '月', '年'],
                  selectedIndex: _range.index,
                  height: 42,
                  onSelect: (index) => setState(() {
                    _range = _ChartRange.values[index];
                    _selectedIndex = null;
                    _selectedRankIndex = null;
                  }),
                ),
                const SizedBox(height: 10),
                _ChartsFilterBar(
                  range: _range,
                  month: month,
                  categories: categories.value ?? const <Category>[],
                  accounts: accounts.value ?? const <Account>[],
                  categoryId: _categoryId,
                  accountId: _accountId,
                  onPickPeriod: _pickPeriod,
                  onPickCategory: () =>
                      _pickCategory(categories.value ?? const <Category>[]),
                  onPickAccount: () =>
                      _pickAccount(accounts.value ?? const <Account>[]),
                  onClear: _clearFilters,
                ),
              ],
            ),
          ),
          Expanded(
            child: loading
                ? const ChartsPageSkeleton()
                : RefreshScaffold(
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
                      padding: EdgeInsets.fromLTRB(
                        20,
                        8,
                        20,
                        MediaQuery.paddingOf(context).bottom + 124,
                      ),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                          decoration: BoxDecoration(
                            color: AppTheme.surface,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _type == TransactionType.expense
                                    ? '这段时间支出'
                                    : '这段时间收入',
                                style: AppType.captionStyle(
                                  color: AppTheme.secondary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                privacyFen(total, hidden: hideAmounts),
                                style: AppType.displayStyle(),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${_averageLabel()} ${privacyFen(average, hidden: hideAmounts)}',
                                style: const TextStyle(
                                  color: AppTheme.secondary,
                                ),
                              ),
                              if (selected != null) ...[
                                const SizedBox(height: 12),
                                _SelectedPointBanner(
                                  point: selected,
                                  color: _type == TransactionType.expense
                                      ? AppTheme.expense
                                      : AppTheme.income,
                                  hideAmounts: hideAmounts,
                                ),
                              ],
                              const SizedBox(height: 12),
                              SizedBox(
                                height: 220,
                                child: _TrendChart(
                                  points: series,
                                  selectedIndex: selectedIndex,
                                  color: _type == TransactionType.expense
                                      ? AppTheme.expense
                                      : AppTheme.income,
                                  axisLabels: _axisLabels(series, _range),
                                  hideAmounts: hideAmounts,
                                  onSelect: (index) =>
                                      setState(() => _selectedIndex = index),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                '点选图表或下方明细，可查看每一段的金额和笔数。',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.muted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _detailTitle(),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._detailPoints(series).map((entry) {
                          final selectedRow = entry.index == selectedIndex;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: selectedRow
                                  ? AppTheme.primarySoft
                                  : AppTheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => setState(
                                  () => _selectedIndex = entry.index,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    12,
                                    14,
                                    12,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 64,
                                        child: Text(
                                          entry.point.detailLabel,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          '${entry.point.count} 笔',
                                          style: const TextStyle(
                                            color: AppTheme.muted,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        privacyFen(
                                          entry.point.value,
                                          hidden: hideAmounts,
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 16),
                        const Text(
                          '分类占比',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (ranking.isEmpty)
                          const EmptyState(
                            icon: Icons.show_chart,
                            title: '这段时间还没有数据',
                            message: '记下几笔之后，这里会显示分类。',
                          )
                        else
                          _CategoryShareCard(
                            ranking: ranking,
                            totalFen: rankTotal,
                            selectedIndex: selectedRankIndex,
                            selected: selectedRank,
                            hideAmounts: hideAmounts,
                            onSelect: (index) =>
                                setState(() => _selectedRankIndex = index),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _applyLaunch(AnalysisLaunch launch) {
    if (_appliedLaunchToken == launch.token) return;
    _appliedLaunchToken = launch.token;
    ref.read(selectedMonthProvider.notifier).setMonth(launch.month);
    setState(() {
      _type = launch.type;
      _range = _ChartRange.month;
      _categoryId = null;
      _accountId = null;
      _selectedIndex = null;
      _selectedRankIndex = null;
    });
  }

  Future<void> _pickPeriod() async {
    switch (_range) {
      case _ChartRange.week:
        return;
      case _ChartRange.month:
        await _pickMonth();
      case _ChartRange.year:
        await _pickYear();
    }
  }

  Future<void> _pickMonth() async {
    final picked = await showMonthPickerSheet(
      context,
      ref.read(selectedMonthProvider),
    );
    if (picked == null || !mounted) return;
    ref.read(selectedMonthProvider.notifier).setMonth(picked);
    setState(() {
      _range = _ChartRange.month;
      _selectedIndex = null;
      _selectedRankIndex = null;
    });
  }

  Future<void> _pickYear() async {
    final now = DateTime.now();
    final current = ref.read(selectedMonthProvider);
    final picked = await showAppActionSheet<int>(
      context: context,
      title: '选择年份',
      items: [
        for (var year = now.year; year >= 2020; year--)
          AppActionSheetItem<int>(
            value: year,
            label: '$year',
            selected: year == current.year,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    ref
        .read(selectedMonthProvider.notifier)
        .setMonth(DateTime(picked, current.month));
    setState(() {
      _range = _ChartRange.year;
      _selectedIndex = null;
      _selectedRankIndex = null;
    });
  }

  Future<void> _pickCategory(List<Category> categories) async {
    final options = [
      for (final category in categories)
        if (category.type == categoryTypeFor(_type)) category,
    ];
    final picked = await showAppActionSheet<String>(
      context: context,
      title: '分类',
      items: [
        const AppActionSheetItem(value: '', label: '全部分类'),
        for (final category in options)
          AppActionSheetItem(
            value: category.id,
            label: category.name,
            selected: _categoryId == category.id,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _categoryId = picked.isEmpty ? null : picked;
      _selectedIndex = null;
      _selectedRankIndex = null;
    });
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final picked = await showAppActionSheet<String>(
      context: context,
      title: '支付方式',
      items: [
        const AppActionSheetItem(value: '', label: '全部支付方式'),
        for (final account in accounts)
          AppActionSheetItem(
            value: account.id,
            label: account.name,
            leading: accountIconGlyph(account, size: 20, color: AppTheme.ink),
            selected: _accountId == account.id,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _accountId = picked.isEmpty ? null : picked;
      _selectedIndex = null;
      _selectedRankIndex = null;
    });
  }

  void _clearFilters() {
    setState(() {
      _categoryId = null;
      _accountId = null;
      _selectedIndex = null;
      _selectedRankIndex = null;
    });
  }

  int _resolvedIndex(List<_ChartPoint> series) {
    if (series.isEmpty) return 0;
    final current = _selectedIndex;
    if (current != null && current >= 0 && current < series.length) {
      return current;
    }
    for (var i = series.length - 1; i >= 0; i--) {
      if (series[i].value > 0) return i;
    }
    return series.length - 1;
  }

  int _resolvedRankIndex(List<_RankItem> ranking) {
    if (ranking.isEmpty) return 0;
    final current = _selectedRankIndex;
    if (current != null && current >= 0 && current < ranking.length) {
      return current;
    }
    return 0;
  }

  String _averageLabel() {
    switch (_range) {
      case _ChartRange.week:
      case _ChartRange.month:
        return '日均';
      case _ChartRange.year:
        return '月均';
    }
  }

  String _detailTitle() {
    switch (_range) {
      case _ChartRange.week:
        return '每日明细';
      case _ChartRange.month:
        return '有记账的日期';
      case _ChartRange.year:
        return '每月明细';
    }
  }

  List<({int index, _ChartPoint point})> _detailPoints(
    List<_ChartPoint> series,
  ) {
    final rows = [
      for (var i = 0; i < series.length; i++) (index: i, point: series[i]),
    ];
    if (_range == _ChartRange.month) {
      return rows
          .where((row) => row.point.value > 0 || row.point.count > 0)
          .toList()
          .reversed
          .toList();
    }
    return rows.reversed.toList();
  }

  List<LedgerTransaction> _scope(
    List<LedgerTransaction> items,
    DateTime month,
    _ChartRange range,
  ) {
    final now = DateTime.now();
    final timed = switch (range) {
      _ChartRange.week => items.where((tx) {
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6));
        return !tx.occurredAt.isBefore(start);
      }),
      _ChartRange.month => items.where(
        (tx) =>
            tx.occurredAt.year == month.year &&
            tx.occurredAt.month == month.month,
      ),
      _ChartRange.year => items.where((tx) {
        final lastMonth = month.year == now.year ? now.month : 12;
        return tx.occurredAt.year == month.year &&
            tx.occurredAt.month <= lastMonth;
      }),
    };
    return [
      for (final tx in timed)
        if ((_categoryId == null || tx.categoryId == _categoryId) &&
            (_accountId == null || tx.accountId == _accountId))
          tx,
    ];
  }

  List<_ChartPoint> _series(
    List<LedgerTransaction> items,
    DateTime month,
    _ChartRange range,
    TransactionType type,
  ) {
    switch (range) {
      case _ChartRange.week:
        final today = DateTime(
          DateTime.now().year,
          DateTime.now().month,
          DateTime.now().day,
        );
        return List.generate(7, (index) {
          final day = today.subtract(Duration(days: 6 - index));
          final dayItems = items.where(
            (tx) =>
                tx.occurredAt.year == day.year &&
                tx.occurredAt.month == day.month &&
                tx.occurredAt.day == day.day,
          );
          return _ChartPoint(
            axisLabel: '${day.month}/${day.day}',
            detailLabel: '${day.month}/${day.day}',
            value: dayItems.fold<int>(0, (sum, tx) => sum + _signed(tx, type)),
            count: dayItems.where((tx) => _signed(tx, type) != 0).length,
          );
        });
      case _ChartRange.month:
        final days = DateTime(month.year, month.month + 1, 0).day;
        return List.generate(days, (index) {
          final day = index + 1;
          final dayItems = items.where((tx) => tx.occurredAt.day == day);
          return _ChartPoint(
            axisLabel: '$day',
            detailLabel: '${month.month}/$day',
            value: dayItems.fold<int>(0, (sum, tx) => sum + _signed(tx, type)),
            count: dayItems.where((tx) => _signed(tx, type) != 0).length,
          );
        });
      case _ChartRange.year:
        return List.generate(12, (index) {
          final monthItems = items.where(
            (tx) => tx.occurredAt.month == index + 1,
          );
          return _ChartPoint(
            axisLabel: '${index + 1}',
            detailLabel: '${index + 1}月',
            value: monthItems.fold<int>(
              0,
              (sum, tx) => sum + _signed(tx, type),
            ),
            count: monthItems.where((tx) => _signed(tx, type) != 0).length,
          );
        });
    }
  }

  List<String> _axisLabels(List<_ChartPoint> points, _ChartRange range) {
    if (points.isEmpty) return const [];
    switch (range) {
      case _ChartRange.week:
        return [for (final point in points) point.axisLabel];
      case _ChartRange.month:
        final labels = <String>{points.first.axisLabel, points.last.axisLabel};
        for (final day in const [5, 10, 15, 20, 25]) {
          if (day < points.length) labels.add(points[day - 1].axisLabel);
        }
        return [
          for (final point in points)
            if (labels.contains(point.axisLabel)) point.axisLabel,
        ];
      case _ChartRange.year:
        return [for (final point in points) point.axisLabel];
    }
  }

  int _signed(LedgerTransaction tx, TransactionType type) {
    if (type == TransactionType.income) {
      return tx.type == TransactionType.income ? tx.amount.fen : 0;
    }
    return signedExpenseFen(tx);
  }

  List<_RankItem> _rank(
    List<LedgerTransaction> items,
    List<Category> categories,
    TransactionType type,
  ) {
    final names = {
      for (final category in categories) category.id: category.name,
    };
    final icons = {
      for (final category in categories) category.id: category.iconKey,
    };
    final map = <String, int>{};
    for (final tx in items) {
      final value = _signed(tx, type);
      if (value == 0) continue;
      map[tx.categoryId] = (map[tx.categoryId] ?? 0) + value;
    }
    final result =
        map.entries
            .map(
              (entry) => _RankItem(
                categoryId: entry.key,
                categoryName: names[entry.key] ?? '未分类',
                iconKey: icons[entry.key] ?? '',
                amount: Money.fromFen(entry.value),
              ),
            )
            .where((item) => item.amount.fen > 0)
            .toList()
          ..sort((a, b) => b.amount.fen.compareTo(a.amount.fen));
    return result;
  }
}

class _SelectedPointBanner extends StatelessWidget {
  const _SelectedPointBanner({
    required this.point,
    required this.color,
    required this.hideAmounts,
  });

  final _ChartPoint point;
  final Color color;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Text(
            point.detailLabel,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 10),
          Text(
            '${point.count} 笔',
            style: const TextStyle(color: AppTheme.secondary),
          ),
          const Spacer(),
          Text(
            privacyFen(point.value, hidden: hideAmounts),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.points,
    required this.selectedIndex,
    required this.color,
    required this.axisLabels,
    required this.hideAmounts,
    required this.onSelect,
  });

  final List<_ChartPoint> points;
  final int selectedIndex;
  final Color color;
  final List<String> axisLabels;
  final bool hideAmounts;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) =>
              onSelect(_indexFor(details.localPosition, size)),
          onHorizontalDragUpdate: (details) =>
              onSelect(_indexFor(details.localPosition, size)),
          child: CustomPaint(
            painter: _YouthLinePainter(
              points: points,
              selectedIndex: selectedIndex,
              color: color,
              axisLabels: axisLabels,
              hideAmounts: hideAmounts,
            ),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }

  int _indexFor(Offset local, Size size) {
    if (points.isEmpty) return 0;
    final plot = _YouthLinePainter.plotRect(size);
    if (points.length == 1) return 0;
    final t = ((local.dx - plot.left) / plot.width).clamp(0.0, 1.0);
    return (t * (points.length - 1)).round();
  }
}

class _ChartPoint {
  const _ChartPoint({
    required this.axisLabel,
    required this.detailLabel,
    required this.value,
    required this.count,
  });

  final String axisLabel;
  final String detailLabel;
  final int value;
  final int count;
}

class _RankItem {
  const _RankItem({
    required this.categoryId,
    required this.categoryName,
    required this.iconKey,
    required this.amount,
  });

  final String categoryId;
  final String categoryName;
  final String iconKey;
  final Money amount;
}

class _CategoryShareCard extends StatelessWidget {
  const _CategoryShareCard({
    required this.ranking,
    required this.totalFen,
    required this.selectedIndex,
    required this.selected,
    required this.hideAmounts,
    required this.onSelect,
  });

  final List<_RankItem> ranking;
  final int totalFen;
  final int selectedIndex;
  final _RankItem? selected;
  final bool hideAmounts;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final slices = [
      for (final item in ranking)
        _ShareSlice(
          color: categoryVisual(item.categoryId, iconKey: item.iconKey).tint,
          fen: item.amount.fen,
        ),
    ];
    final selectedPercent = _sharePercent(selected?.amount.fen ?? 0, totalFen);

    return Container(
      key: const Key('category-share-card'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 168,
            child: ClipRect(
              child: _CategoryShareChart(
                slices: slices,
                selectedIndex: selectedIndex,
                onSelect: onSelect,
                centerTitle: selected?.categoryName ?? '合计',
                centerValue: selectedPercent,
                centerHint: selected == null
                    ? privacyFen(totalFen, hidden: hideAmounts)
                    : privacyYuan(selected!.amount, hidden: hideAmounts),
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < ranking.length; i++)
            _CategoryShareRow(
              item: ranking[i],
              percent: _sharePercent(ranking[i].amount.fen, totalFen),
              selected: i == selectedIndex,
              hideAmounts: hideAmounts,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _CategoryShareRow extends StatelessWidget {
  const _CategoryShareRow({
    required this.item,
    required this.percent,
    required this.selected,
    required this.hideAmounts,
    required this.onTap,
  });

  final _RankItem item;
  final String percent;
  final bool selected;
  final bool hideAmounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final visual = categoryVisual(item.categoryId, iconKey: item.iconKey);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppTheme.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: visual.tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(visual.icon, size: 16, color: visual.tint),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.categoryName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(percent, style: const TextStyle(color: AppTheme.muted)),
                const SizedBox(width: 10),
                Text(
                  privacyYuan(item.amount, hidden: hideAmounts),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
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

class _CategoryShareChart extends StatelessWidget {
  const _CategoryShareChart({
    required this.slices,
    required this.selectedIndex,
    required this.onSelect,
    required this.centerTitle,
    required this.centerValue,
    required this.centerHint,
  });

  final List<_ShareSlice> slices;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final String centerTitle;
  final String centerValue;
  final String centerHint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return SizedBox.expand(
          child: GestureDetector(
            key: const Key('category-share-chart'),
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              final index = _ShareChartPainter.indexFor(
                details.localPosition,
                size,
                slices,
              );
              if (index != null) onSelect(index);
            },
            child: Semantics(
              label: '分类占比扇形图',
              child: CustomPaint(
                painter: _ShareChartPainter(
                  slices: slices,
                  selectedIndex: selectedIndex,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerTitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        centerValue,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        centerHint,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.muted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ShareSlice {
  const _ShareSlice({required this.color, required this.fen});

  final Color color;
  final int fen;
}

class _ShareChartPainter extends CustomPainter {
  const _ShareChartPainter({required this.slices, required this.selectedIndex});

  final List<_ShareSlice> slices;
  final int selectedIndex;

  static const _stroke = 22.0;
  static const _selectedStroke = 26.0;
  static const _gap = 0.035;

  static Rect ringRect(Size size, {double inflate = 0}) {
    final side = math.max(
      0.0,
      math.min(size.width, size.height) - _selectedStroke - 20 + inflate,
    );
    return Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
  }

  static int? indexFor(Offset local, Size size, List<_ShareSlice> slices) {
    if (slices.isEmpty) return null;
    final rect = ringRect(size);
    final center = rect.center;
    final radius = rect.width / 2;
    final distance = (local - center).distance;
    final inner = radius - _selectedStroke / 2 - 8;
    final outer = radius + _selectedStroke / 2 + 8;
    if (distance < inner || distance > outer) return null;

    final total = slices.fold<int>(0, (sum, slice) => sum + slice.fen);
    if (total <= 0) return null;

    var angle =
        math.atan2(local.dy - center.dy, local.dx - center.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;

    var start = 0.0;
    for (var i = 0; i < slices.length; i++) {
      final sweep = math.pi * 2 * slices[i].fen / total;
      if (angle >= start && angle < start + sweep) return i;
      start += sweep;
    }
    return slices.length - 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (slices.isEmpty) return;
    final total = slices.fold<int>(0, (sum, slice) => sum + slice.fen);
    if (total <= 0) return;

    if (slices.length == 1) {
      final rect = ringRect(size, inflate: selectedIndex == 0 ? 6 : 0);
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..color = slices.first.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = selectedIndex == 0 ? _selectedStroke : _stroke
          ..strokeCap = StrokeCap.butt,
      );
      return;
    }

    var start = -math.pi / 2;
    for (var i = 0; i < slices.length; i++) {
      final sweep = math.pi * 2 * slices[i].fen / total;
      final selected = i == selectedIndex;
      final gap = sweep > _gap * 2.4 ? _gap : 0.0;
      final rect = ringRect(size, inflate: selected ? 6 : 0);
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = slices[i].color
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? _selectedStroke : _stroke
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ShareChartPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.selectedIndex != selectedIndex;
}

String _sharePercent(int fen, int totalFen) {
  if (totalFen <= 0) return '0.0%';
  final percent = (fen * 100 / totalFen).clamp(0.0, 100.0);
  if (fen > 0 && percent < 0.05) return '<0.1%';
  return '${percent.toStringAsFixed(1)}%';
}

class _YouthLinePainter extends CustomPainter {
  const _YouthLinePainter({
    required this.points,
    required this.selectedIndex,
    required this.color,
    required this.axisLabels,
    required this.hideAmounts,
  });

  final List<_ChartPoint> points;
  final int selectedIndex;
  final Color color;
  final List<String> axisLabels;
  final bool hideAmounts;

  static const _left = 42.0;
  static const _right = 8.0;
  static const _top = 22.0;
  static const _bottom = 24.0;

  static Rect plotRect(Size size) {
    return Rect.fromLTRB(
      _left,
      _top,
      size.width - _right,
      size.height - _bottom,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final plot = plotRect(size);
    final values = points.map((point) => point.value).toList();
    final maxValue = _niceMax(
      values.fold<int>(0, (max, value) => value > max ? value : max),
    );
    final grid = Paint()
      ..color = AppTheme.line
      ..strokeWidth = 1;
    final labelStyle = const TextStyle(
      fontSize: 10,
      color: AppTheme.muted,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    for (final tick in [0.0, 0.5, 1.0]) {
      final y = plot.bottom - plot.height * tick;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final text = TextPainter(
        text: TextSpan(
          text: privacyFen((maxValue * tick).round(), hidden: hideAmounts),
          style: labelStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: _left - 6);
      text.paint(canvas, Offset(_left - 6 - text.width, y - text.height / 2));
    }

    Offset pointAt(int index) {
      final x = points.length == 1
          ? plot.center.dx
          : plot.left + plot.width * index / (points.length - 1);
      final y = plot.bottom - (values[index] / maxValue) * plot.height;
      return Offset(x, y);
    }

    final fill = Path();
    final line = Path();
    for (var i = 0; i < values.length; i++) {
      final offset = pointAt(i);
      if (i == 0) {
        line.moveTo(offset.dx, offset.dy);
        fill.moveTo(offset.dx, plot.bottom);
        fill.lineTo(offset.dx, offset.dy);
      } else {
        line.lineTo(offset.dx, offset.dy);
        fill.lineTo(offset.dx, offset.dy);
      }
    }
    fill.lineTo(pointAt(values.length - 1).dx, plot.bottom);
    fill.close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(plot),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < values.length; i++) {
      final offset = pointAt(i);
      final selected = i == selectedIndex;
      if (values[i] > 0 || selected) {
        canvas.drawCircle(offset, selected ? 5.2 : 3.2, Paint()..color = color);
        if (selected) {
          canvas.drawCircle(
            offset,
            8.5,
            Paint()
              ..color = color.withValues(alpha: 0.18)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3,
          );
        }
      }
    }

    if (selectedIndex >= 0 && selectedIndex < points.length) {
      final selected = pointAt(selectedIndex);
      canvas.drawLine(
        Offset(selected.dx, plot.top),
        Offset(selected.dx, plot.bottom),
        Paint()
          ..color = color.withValues(alpha: 0.28)
          ..strokeWidth = 1,
      );
      final valueText = TextPainter(
        text: TextSpan(
          text: privacyFen(values[selectedIndex], hidden: hideAmounts),
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (selected.dx - valueText.width / 2).clamp(
        plot.left,
        plot.right - valueText.width,
      );
      valueText.paint(canvas, Offset(dx, 2));
    }

    final visible = axisLabels.toSet();
    for (var i = 0; i < points.length; i++) {
      if (!visible.contains(points[i].axisLabel)) continue;
      final text = TextPainter(
        text: TextSpan(text: points[i].axisLabel, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = pointAt(i).dx;
      final dx = (x - text.width / 2).clamp(0.0, size.width - text.width);
      text.paint(canvas, Offset(dx, plot.bottom + 6));
    }
  }

  int _niceMax(int maxFen) {
    if (maxFen <= 0) return 10000;
    final yuan = maxFen / 100;
    final magnitude = _magnitude(yuan);
    final normalized = yuan / magnitude;
    final nice = normalized <= 1
        ? 1
        : normalized <= 2
        ? 2
        : normalized <= 5
        ? 5
        : 10;
    return (nice * magnitude * 100).round();
  }

  double _magnitude(double value) {
    var magnitude = 1.0;
    var current = value;
    while (current >= 10) {
      current /= 10;
      magnitude *= 10;
    }
    while (current < 1 && current > 0) {
      current *= 10;
      magnitude /= 10;
    }
    return magnitude;
  }

  @override
  bool shouldRepaint(covariant _YouthLinePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.color != color ||
      oldDelegate.axisLabels != axisLabels ||
      oldDelegate.hideAmounts != hideAmounts;
}

class _ChartsFilterBar extends StatelessWidget {
  const _ChartsFilterBar({
    required this.range,
    required this.month,
    required this.categories,
    required this.accounts,
    required this.categoryId,
    required this.accountId,
    required this.onPickPeriod,
    required this.onPickCategory,
    required this.onPickAccount,
    required this.onClear,
  });

  final _ChartRange range;
  final DateTime month;
  final List<Category> categories;
  final List<Account> accounts;
  final String? categoryId;
  final String? accountId;
  final VoidCallback onPickPeriod;
  final VoidCallback onPickCategory;
  final VoidCallback onPickAccount;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasFilter = categoryId != null || accountId != null;
    return Wrap(
      spacing: 0,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ChartsFilterChip(
          key: const Key('charts-month-filter'),
          label: _periodLabel(),
          selected: true,
          onTap: range == _ChartRange.week ? null : onPickPeriod,
        ),
        _ChartsFilterChip(
          label: _categoryLabel(),
          selected: categoryId != null,
          onTap: onPickCategory,
        ),
        _ChartsFilterChip(
          label: _accountLabel(),
          selected: accountId != null,
          onTap: onPickAccount,
        ),
        if (hasFilter)
          TextButton(onPressed: onClear, child: const Text('清除筛选')),
      ],
    );
  }

  String _periodLabel() {
    switch (range) {
      case _ChartRange.week:
        return '近7天';
      case _ChartRange.month:
        return '${month.year}年${month.month}月';
      case _ChartRange.year:
        return '${month.year}年';
    }
  }

  String _categoryLabel() {
    final id = categoryId;
    if (id == null) return '分类';
    for (final category in categories) {
      if (category.id == id) return category.name;
    }
    return '分类';
  }

  String _accountLabel() {
    final id = accountId;
    if (id == null) return '支付方式';
    for (final account in accounts) {
      if (account.id == id) return account.name;
    }
    return '支付方式';
  }
}

class _ChartsFilterChip extends StatelessWidget {
  const _ChartsFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        label: Text(label),
        onPressed: onTap,
        backgroundColor: selected ? AppTheme.primarySoft : AppTheme.surface,
        side: BorderSide(color: selected ? AppTheme.primary : AppTheme.line),
      ),
    );
  }
}
