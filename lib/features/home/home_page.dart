import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_widgets.dart';
import '../../core/money/money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../chat/assistant_avatar.dart';
import '../chat/chat_page.dart';
import '../record/record_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({
    super.key,
    required this.pendingCount,
    required this.onOpenInbox,
  });

  final int pendingCount;
  final VoidCallback onOpenInbox;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const _pageSize = 20;
  int _visibleCount = _pageSize;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  DateTime? _pagedMonth;

  Future<void> _refresh() async {
    ref.invalidate(summaryProvider);
    ref.invalidate(transactionsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(monthlyBudgetProvider);
    ref.invalidate(draftsProvider);
    try {
      await Future.wait([
        ref.read(summaryProvider.future),
        ref.read(transactionsProvider.future),
        ref.read(categoriesProvider.future),
        ref.read(monthlyBudgetProvider.future),
        ref.read(draftsProvider.future),
      ]);
    } catch (_) {
      rethrow;
    }
  }

  Future<void> _loadMore(int total) async {
    if (_loadingMore || _visibleCount >= total) return;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    setState(() {
      _visibleCount = (_visibleCount + _pageSize).clamp(0, total);
      _loadingMore = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(selectedMonthProvider);
    if (_pagedMonth != month) {
      _pagedMonth = month;
      _visibleCount = _pageSize;
      _loadMoreFailed = false;
    }
    final summary = ref.watch(summaryProvider);
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final budgetFen = ref.watch(monthlyBudgetProvider).value ?? 0;
    final modelReady =
        ref.watch(modelSettingsProvider).asData?.value.isReady == true;
    if (summary.hasError && !summary.hasValue) {
      return AppError(
        message: '${summary.error}',
        onRetry: () => ref.invalidate(summaryProvider),
      );
    }
    final summaryValue = summary.value;
    final income = summaryValue?.monthIncome ?? Money.zero();
    final expense = summaryValue?.monthExpense ?? Money.zero();
    final todayExpense = summaryValue?.todayExpense ?? Money.zero();
    final now = DateTime.now();
    final viewingCurrentMonth =
        month.year == now.year && month.month == now.month;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final dailyAverage = daysInMonth <= 0
        ? Money.zero()
        : Money.fromFen((expense.fen / daysInMonth).round());
    final balance = income - expense;
    final budgetRatio = budgetFen <= 0
        ? 0.0
        : (expense.fen / budgetFen).clamp(0.0, 1.0);
    final initialLoading = !summary.hasValue && summary.isLoading;

    return ColoredBox(
      color: AppTheme.canvas,
      child: Column(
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '今天也要记一笔',
                            style: TextStyle(
                              color: AppTheme.secondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InkWell(
                              onTap: () async {
                                final picked = await showMonthPickerSheet(
                                  context,
                                  month,
                                );
                                if (picked != null) {
                                  ref
                                      .read(selectedMonthProvider.notifier)
                                      .setMonth(picked);
                                }
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: Center(
                                        child: Icon(
                                          Icons.calendar_month_rounded,
                                          size: 22,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        '${month.year}年${month.month}月',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 22,
                                          height: 1,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.ink,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: Center(
                                        child: Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 26,
                                          color: AppTheme.secondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.pendingCount > 0)
                      _HomePendingButton(
                        count: widget.pendingCount,
                        onTap: widget.onOpenInbox,
                      ),
                    if (modelReady) ...[
                      if (widget.pendingCount > 0) const SizedBox(width: 8),
                      _HomeAiButton(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ChatPage(),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                if (initialLoading)
                  const HomeHeroSkeleton()
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                    decoration: BoxDecoration(
                      color: AppTheme.primary,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: AppTheme.cardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '本月结余',
                          style: TextStyle(
                            color: Color(0xCCFFFFFF),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          balance.formatYuan(withSymbol: false),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            height: 1,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _HeroMetric(
                                label: '收入',
                                value: income.formatYuan(withSymbol: false),
                              ),
                            ),
                            Expanded(
                              child: _HeroMetric(
                                label: '支出',
                                value: expense.formatYuan(withSymbol: false),
                              ),
                            ),
                            Expanded(
                              child: _HeroMetric(
                                label: viewingCurrentMonth ? '今日支出' : '日均支出',
                                value:
                                    (viewingCurrentMonth
                                            ? todayExpense
                                            : dailyAverage)
                                        .formatYuan(withSymbol: false),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (budgetFen > 0 && !initialLoading) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              '本月预算',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const Spacer(),
                            Text(
                              '${expense.formatYuan(withSymbol: false)} / ${Money.fromFen(budgetFen).formatYuan(withSymbol: false)}',
                              style: const TextStyle(
                                color: AppTheme.secondary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: budgetRatio,
                            minHeight: 8,
                            backgroundColor: AppTheme.chip,
                            color: budgetRatio >= 1
                                ? AppTheme.expense
                                : AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(child: _buildTransactions(month, transactions, categories)),
        ],
      ),
    );
  }

  Widget _buildTransactions(
    DateTime month,
    AsyncValue<List<LedgerTransaction>> transactions,
    AsyncValue<List<Category>> categories,
  ) {
    if (transactions.hasError && !transactions.hasValue) {
      return AppError(
        message: '${transactions.error}',
        onRetry: () => ref.invalidate(transactionsProvider),
      );
    }
    if (!transactions.hasValue) {
      return const SkeletonList();
    }

    final items = transactions.requireValue;
    final monthItems = items.where((tx) {
      return tx.occurredAt.year == month.year &&
          tx.occurredAt.month == month.month;
    }).toList();

    return RefreshScaffold(
      onRefresh: _refresh,
      child: monthItems.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 108,
              ),
              children: const [
                SizedBox(height: 48),
                EmptyState(
                  icon: Icons.bolt_rounded,
                  title: '这个月还没有账',
                  message: '点底部中间的记账，就能记一笔、截图记账或拍照记账。',
                ),
              ],
            )
          : _TransactionList(
              items: monthItems.take(_visibleCount).toList(),
              total: monthItems.length,
              categories: categories.value ?? <Category>[],
              loadingMore: _loadingMore,
              loadMoreFailed: _loadMoreFailed,
              onLoadMore: () => _loadMore(monthItems.length),
              onRetryMore: () => _loadMore(monthItems.length),
              onOpen: (tx) => _openEditor(tx),
              onMore: (tx) => _openActions(tx),
              onDelete: (tx) => _confirmDelete(tx),
            ),
    );
  }

  Future<void> _openEditor(LedgerTransaction tx) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RecordPage(transaction: tx)),
    );
  }

  Future<void> _openActions(LedgerTransaction tx) async {
    final action = await showAppActionSheet<String>(
      context: context,
      title: tx.merchant,
      items: const [
        AppActionSheetItem(
          value: 'edit',
          label: '修改',
          icon: Icons.edit_rounded,
        ),
        AppActionSheetItem(
          value: 'delete',
          label: '删除',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _openEditor(tx);
      return;
    }
    await _confirmDelete(tx);
  }

  Future<void> _confirmDelete(LedgerTransaction tx) async {
    await showAppConfirmDialog(
      context: context,
      title: '删除这笔账？',
      message: '${tx.merchant}  ${tx.amount.formatYuan()}',
      confirmLabel: '删除',
      destructive: true,
      onConfirm: () async {
        await ref.read(deleteTransactionProvider).call(tx.id);
        ref.read(ledgerTickProvider.notifier).bump();
      },
    );
  }
}

class _TransactionList extends StatelessWidget {
  const _TransactionList({
    required this.items,
    required this.total,
    required this.categories,
    required this.loadingMore,
    required this.loadMoreFailed,
    required this.onLoadMore,
    required this.onRetryMore,
    required this.onOpen,
    required this.onMore,
    required this.onDelete,
  });

  final List<LedgerTransaction> items;
  final int total;
  final List<Category> categories;
  final bool loadingMore;
  final bool loadMoreFailed;
  final VoidCallback onLoadMore;
  final VoidCallback onRetryMore;
  final ValueChanged<LedgerTransaction> onOpen;
  final ValueChanged<LedgerTransaction> onMore;
  final ValueChanged<LedgerTransaction> onDelete;

  @override
  Widget build(BuildContext context) {
    final categoryNames = {
      for (final category in categories) category.id: category.name,
    };
    final categoryIcons = {
      for (final category in categories) category.id: category.iconKey,
    };
    final groups = <DateTime, List<LedgerTransaction>>{};
    for (final tx in items) {
      final day = DateTime(
        tx.occurredAt.year,
        tx.occurredAt.month,
        tx.occurredAt.day,
      );
      groups.putIfAbsent(day, () => []).add(tx);
    }
    final hasMore = items.length < total;
    final footerStatus = loadMoreFailed
        ? LoadStatus.error
        : loadingMore
        ? LoadStatus.loadingMore
        : hasMore
        ? LoadStatus.idle
        : LoadStatus.empty;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 80 &&
            hasMore &&
            !loadingMore) {
          onLoadMore();
        }
        return false;
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          MediaQuery.paddingOf(context).bottom + 108,
        ),
        itemCount: groups.length + 1,
        itemBuilder: (context, index) {
          if (index == groups.length) {
            return LoadMoreFooter(status: footerStatus, onRetry: onRetryMore);
          }
          final day = groups.keys.elementAt(index);
          final dayItems = groups[day]!;
          final expenseFen = dayItems.fold<int>(
            0,
            (sum, tx) => sum + signedExpenseFen(tx),
          );
          return Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      dayHeaderLabel(day),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      Money.fromFen(expenseFen).formatYuan(withSymbol: false),
                      style: const TextStyle(
                        color: AppTheme.muted,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                for (final tx in dayItems)
                  LedgerRow(
                    key: ValueKey(tx.id),
                    transaction: tx,
                    categoryName: categoryNames[tx.categoryId] ?? '未分类',
                    categoryIconKey: categoryIcons[tx.categoryId] ?? '',
                    onTap: () => onOpen(tx),
                    onLongPress: () => onMore(tx),
                    onDelete: () => onDelete(tx),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF)),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _HomePendingButton extends StatelessWidget {
  const _HomePendingButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = '有 $count 笔需要确认';
    final badge = count > 99 ? '99+' : '$count';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Badge(
                  label: Text(badge),
                  backgroundColor: AppTheme.expense,
                  textColor: Colors.white,
                  child: const Icon(
                    Icons.pending_actions_rounded,
                    size: 24,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeAiButton extends ConsumerWidget {
  const _HomeAiButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name =
        ref.watch(assistantProfileProvider).asData?.value.name ??
        AssistantProfile.defaultName;
    return Tooltip(
      message: name,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: const AssistantAvatar(size: 44),
        ),
      ),
    );
  }
}
