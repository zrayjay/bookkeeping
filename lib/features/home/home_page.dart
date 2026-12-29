import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_widgets.dart';
import '../../core/money/money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_summary.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../chat/assistant_avatar.dart';
import '../chat/chat_page.dart';
import '../ledger/actions/ledger_batch_actions.dart';
import '../ledger/ledger_manage_page.dart';
import '../ledger/recurring_page.dart';
import '../settings/auto_backup_page.dart';
import '../ledger/selection/ledger_selection.dart';
import '../ledger/widgets/ledger_selection_bar.dart';
import '../record/record_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({
    super.key,
    required this.pendingCount,
    required this.onOpenInbox,
    this.visible = true,
  });

  final int pendingCount;
  final VoidCallback onOpenInbox;
  final bool visible;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with SingleTickerProviderStateMixin {
  static const _pageSize = 20;
  int _visibleCount = _pageSize;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  DateTime? _pagedMonth;
  DateTime? _shownMonth;
  final _selection = LedgerSelection();
  final _batchCoordinator = const LedgerBatchCoordinator();
  _HomeMonthSnapshot? _outgoingMonth;
  _HomeMonthSnapshot? _latestSnapshot;
  int _slideSign = 1;
  late final AnimationController _monthSlide;

  @override
  void initState() {
    super.initState();
    _monthSlide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _outgoingMonth = null);
        }
      });
  }

  @override
  void dispose() {
    _monthSlide.dispose();
    super.dispose();
  }

  void _onMonthSelected(DateTime next) {
    final current = _shownMonth;
    if (current == null ||
        (current.year == next.year && current.month == next.month)) {
      return;
    }
    final outgoing = _latestSnapshot;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _slideSign = next.isAfter(current) ? 1 : -1;
      _shownMonth = DateTime(next.year, next.month);
      _visibleCount = _pageSize;
      _loadMoreFailed = false;
      _pagedMonth = _shownMonth;
      if (reduceMotion || outgoing == null) {
        _outgoingMonth = null;
        _monthSlide.value = 1;
      } else {
        _outgoingMonth = outgoing;
        _monthSlide.forward(from: 0);
      }
    });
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
    final selectedMonth = ref.watch(selectedMonthProvider);
    _shownMonth ??= DateTime(selectedMonth.year, selectedMonth.month);
    final summary = ref.watch(summaryProvider);
    final monthChanged = _shownMonth!.year != selectedMonth.year ||
        _shownMonth!.month != selectedMonth.month;
    if (monthChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final latest = ref.read(selectedMonthProvider);
        if (_shownMonth!.year == latest.year &&
            _shownMonth!.month == latest.month) {
          return;
        }
        _onMonthSelected(latest);
      });
    }
    final month = _shownMonth!;
    if (_pagedMonth != month) {
      _pagedMonth = month;
      _visibleCount = _pageSize;
      _loadMoreFailed = false;
      _selection.exit();
    }
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final accounts = ref.watch(accountsProvider);
    final budgetFen = ref.watch(monthlyBudgetProvider).value ?? 0;
    final dueRecurring = ref.watch(dueRecurringBillsProvider).asData?.value ?? const [];
    final backupSettings = ref.watch(autoBackupSettingsProvider).asData?.value;
    final backupOverdue = backupSettings?.overdue(ref.watch(clockProvider).now()) == true;
    final modelReady =
        ref.watch(modelSettingsProvider).asData?.value.isReady == true;
    if (summary.hasError && !summary.hasValue) {
      return AppError(
        message: '${summary.error}',
        onRetry: () => ref.invalidate(summaryProvider),
      );
    }
    final summaryValue = summary.value;
    final summaryMatchesShown = summaryValue != null &&
        summaryValue.month.year == month.year &&
        summaryValue.month.month == month.month;
    final income =
        summaryMatchesShown ? summaryValue.monthIncome : Money.zero();
    final expense =
        summaryMatchesShown ? summaryValue.monthExpense : Money.zero();
    final todayExpense =
        summaryMatchesShown ? summaryValue.todayExpense : Money.zero();
    final now = ref.watch(clockProvider).now();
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
    final initialLoading = (!summary.hasValue && summary.isLoading) ||
        (summaryValue != null && !summaryMatchesShown && !summary.hasError);

    return PopScope(
      canPop: !widget.visible || !_selection.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.visible && _selection.active) {
          setState(_selection.exit);
        }
      },
      child: ColoredBox(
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
                          Text(
                            _selection.active ? '已选 ${_selection.count} 笔' : '今天也要记一笔',
                            style: const TextStyle(
                              color: AppTheme.secondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InkWell(
                              onTap: _monthSlide.isAnimating || _selection.active
                                  ? null
                                  : () async {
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
                                      child: AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 320,
                                        ),
                                        switchInCurve: Curves.easeOutCubic,
                                        switchOutCurve: Curves.easeInCubic,
                                        transitionBuilder: (child, animation) {
                                          final incoming =
                                              child.key == ValueKey(month);
                                          final begin = Offset(
                                            0,
                                            incoming
                                                ? (_slideSign > 0 ? -0.45 : 0.45)
                                                : (_slideSign > 0 ? 0.45 : -0.45),
                                          );
                                          return ClipRect(
                                            child: SlideTransition(
                                              position: Tween<Offset>(
                                                begin: begin,
                                                end: Offset.zero,
                                              ).animate(animation),
                                              child: FadeTransition(
                                                opacity: animation,
                                                child: child,
                                              ),
                                            ),
                                          );
                                        },
                                        child: Text(
                                          '${month.year}年${month.month}月',
                                          key: ValueKey(month),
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
                          if (!_selection.active) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _HomeHeaderAction(
                                  tooltip: '搜索账单',
                                  icon: Icons.search_rounded,
                                  label: '搜索',
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            LedgerManagePage(initialMonth: month),
                                      ),
                                    );
                                  },
                                ),
                                if ((transactions.value ?? const []).any((tx) {
                                  return tx.occurredAt.year == month.year &&
                                      tx.occurredAt.month == month.month;
                                })) ...[
                                  const SizedBox(width: 8),
                                  _HomeHeaderAction(
                                    tooltip: '选择账单',
                                    icon: Icons.checklist_rounded,
                                    label: '选择',
                                    onTap: () => setState(_selection.enter),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_selection.active) ...[
                      TextButton(
                        onPressed: () {
                          final items = (transactions.value ?? const <LedgerTransaction>[])
                              .where((tx) {
                            return tx.occurredAt.year == month.year &&
                                tx.occurredAt.month == month.month;
                          });
                          setState(() {
                            _selection.selectAll(items.map((item) => item.id));
                          });
                        },
                        child: const Text('全选'),
                      ),
                      TextButton(
                        onPressed: () => setState(_selection.exit),
                        child: const Text('取消'),
                      ),
                    ] else ...[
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
                  ],
                ),
              ],
            ),
          ),
          if (!_selection.active && (dueRecurring.isNotEmpty || backupOverdue))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                children: [
                  if (dueRecurring.isNotEmpty)
                    _HomeNoticeBanner(
                      icon: Icons.event_repeat_rounded,
                      text: '有 ${dueRecurring.length} 笔周期账待入账',
                      action: '去处理',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const RecurringPage()),
                        );
                      },
                    ),
                  if (dueRecurring.isNotEmpty && backupOverdue) const SizedBox(height: 8),
                  if (backupOverdue)
                    _HomeNoticeBanner(
                      icon: Icons.backup_rounded,
                      text: '账本该备份了',
                      action: '去备份',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const AutoBackupPage()),
                        );
                      },
                    ),
                ],
              ),
            ),
          Expanded(
            child: _buildMonthCards(
              selectedMonth: selectedMonth,
              month: month,
              summary: summary,
              transactions: transactions,
              categories: categories,
              budgetFen: budgetFen,
              income: income,
              expense: expense,
              todayExpense: todayExpense,
              dailyAverage: dailyAverage,
              balance: balance,
              budgetRatio: budgetRatio,
              viewingCurrentMonth: viewingCurrentMonth,
              initialLoading: initialLoading,
              summaryMatchesShown: summaryMatchesShown,
            ),
          ),
          if (_selection.active)
            Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 84,
              ),
              child: LedgerSelectionBar(
                selectedCount: _selection.count,
                busy: false,
                safeArea: false,
                onDelete: () =>
                    _deleteSelected(transactions.value ?? const [], month),
                onRecategorize: () => _recategorizeSelected(
                  transactions.value ?? const [],
                  categories.value ?? const [],
                  month,
                ),
                onReaccount: () => _reaccountSelected(
                  transactions.value ?? const [],
                  accounts.value ?? const [],
                  month,
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }

  Widget _buildMonthCards({
    required DateTime selectedMonth,
    required DateTime month,
    required AsyncValue<LedgerSummary> summary,
    required AsyncValue<List<LedgerTransaction>> transactions,
    required AsyncValue<List<Category>> categories,
    required int budgetFen,
    required Money income,
    required Money expense,
    required Money todayExpense,
    required Money dailyAverage,
    required Money balance,
    required double budgetRatio,
    required bool viewingCurrentMonth,
    required bool initialLoading,
    required bool summaryMatchesShown,
  }) {
    final pendingMonthChange =
        selectedMonth.year != month.year || selectedMonth.month != month.month;
    if (!pendingMonthChange &&
        !initialLoading &&
        summaryMatchesShown &&
        transactions.hasValue) {
      _latestSnapshot = _HomeMonthSnapshot(
        month: month,
        income: income,
        expense: expense,
        highlight: viewingCurrentMonth ? todayExpense : dailyAverage,
        highlightLabel: viewingCurrentMonth ? '今日支出' : '日均支出',
        balance: balance,
        budgetFen: budgetFen,
        budgetRatio: budgetRatio,
        items: transactions.requireValue.where((tx) {
          return tx.occurredAt.year == month.year &&
              tx.occurredAt.month == month.month;
        }).toList(),
        categories: categories.value ?? <Category>[],
        visibleCount: _visibleCount,
      );
    }

    if (pendingMonthChange && _latestSnapshot != null) {
      return _monthBodyFromSnapshot(_latestSnapshot!, pullEnabled: false);
    }

    final incoming = _HomeMonthBody(
      month: month,
      income: income,
      expense: expense,
      highlight: viewingCurrentMonth ? todayExpense : dailyAverage,
      highlightLabel: viewingCurrentMonth ? '今日支出' : '日均支出',
      balance: balance,
      budgetFen: budgetFen,
      budgetRatio: budgetRatio,
      initialLoading: initialLoading,
      transactions: transactions,
      categories: categories.value ?? <Category>[],
      visibleCount: _visibleCount,
      loadingMore: _loadingMore,
      loadMoreFailed: _loadMoreFailed,
      pullEnabled: !_monthSlide.isAnimating && !_selection.active,
      selecting: _selection.active,
      selectedIds: _selection.ids,
      onToggle: _toggleSelected,
      onLoadMore: _loadMore,
      onNextMonth: () {
        ref
            .read(selectedMonthProvider.notifier)
            .setMonth(DateTime(month.year, month.month + 1));
      },
      onPreviousMonth: () {
        ref
            .read(selectedMonthProvider.notifier)
            .setMonth(DateTime(month.year, month.month - 1));
      },
      onOpen: _openEditor,
      onDelete: _confirmDelete,
      onRetrySummary: () => ref.invalidate(summaryProvider),
      onRetryTransactions: () => ref.invalidate(transactionsProvider),
      summaryError: summary.hasError && !summaryMatchesShown
          ? '${summary.error}'
          : null,
    );

    final outgoing = _outgoingMonth;
    if (outgoing == null) return incoming;

    return _MonthCardScroller(
      animation: _monthSlide,
      slideSign: _slideSign,
      outgoing: _monthBodyFromSnapshot(outgoing, pullEnabled: false),
      incoming: incoming,
    );
  }

  Widget _monthBodyFromSnapshot(
    _HomeMonthSnapshot snapshot, {
    required bool pullEnabled,
  }) {
    return _HomeMonthBody(
      month: snapshot.month,
      income: snapshot.income,
      expense: snapshot.expense,
      highlight: snapshot.highlight,
      highlightLabel: snapshot.highlightLabel,
      balance: snapshot.balance,
      budgetFen: snapshot.budgetFen,
      budgetRatio: snapshot.budgetRatio,
      initialLoading: false,
      transactions: AsyncValue.data(snapshot.items),
      categories: snapshot.categories,
      visibleCount: snapshot.visibleCount,
      loadingMore: false,
      loadMoreFailed: false,
      pullEnabled: pullEnabled,
      selecting: false,
      selectedIds: const {},
      onToggle: (_) {},
      onLoadMore: (_) async {},
      onNextMonth: () {},
      onPreviousMonth: () {},
      onOpen: (_) {},
      onDelete: (_) {},
      onRetrySummary: () {},
      onRetryTransactions: () {},
    );
  }


  Future<void> _openEditor(LedgerTransaction tx) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RecordPage(transaction: tx)),
    );
  }

  void _toggleSelected(LedgerTransaction tx) {
    setState(() => _selection.toggle(tx.id));
  }

  List<LedgerTransaction> _selectedMonthItems(
    List<LedgerTransaction> items,
    DateTime month,
  ) {
    return _selection.selectedOf([
      for (final tx in items)
        if (tx.occurredAt.year == month.year && tx.occurredAt.month == month.month) tx,
    ]);
  }

  Future<void> _deleteSelected(List<LedgerTransaction> items, DateTime month) async {
    final deleted = await _batchCoordinator.execute(
      action: const DeleteLedgerBatchAction(),
      context: context,
      ref: ref,
      items: _selectedMonthItems(items, month),
    );
    if (deleted && mounted) {
      setState(_selection.exit);
    }
  }

  Future<void> _recategorizeSelected(
    List<LedgerTransaction> items,
    List<Category> categories,
    DateTime month,
  ) async {
    final changed = await _batchCoordinator.execute(
      action: RecategorizeLedgerBatchAction(categories: categories),
      context: context,
      ref: ref,
      items: _selectedMonthItems(items, month),
    );
    if (changed && mounted) {
      setState(_selection.exit);
    }
  }

  Future<void> _reaccountSelected(
    List<LedgerTransaction> items,
    List<Account> accounts,
    DateTime month,
  ) async {
    final changed = await _batchCoordinator.execute(
      action: ReaccountLedgerBatchAction(accounts: accounts),
      context: context,
      ref: ref,
      items: _selectedMonthItems(items, month),
    );
    if (changed && mounted) {
      setState(_selection.exit);
    }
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

class _HomeMonthSnapshot {
  const _HomeMonthSnapshot({
    required this.month,
    required this.income,
    required this.expense,
    required this.highlight,
    required this.highlightLabel,
    required this.balance,
    required this.budgetFen,
    required this.budgetRatio,
    required this.items,
    required this.categories,
    required this.visibleCount,
  });

  final DateTime month;
  final Money income;
  final Money expense;
  final Money highlight;
  final String highlightLabel;
  final Money balance;
  final int budgetFen;
  final double budgetRatio;
  final List<LedgerTransaction> items;
  final List<Category> categories;
  final int visibleCount;
}

class _MonthCardScroller extends StatelessWidget {
  const _MonthCardScroller({
    required this.animation,
    required this.slideSign,
    required this.outgoing,
    required this.incoming,
  });

  final Animation<double> animation;
  final int slideSign;
  final Widget outgoing;
  final Widget incoming;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final t = Curves.easeOutCubic.transform(animation.value);
            final incomingDy = -slideSign * (1 - t) * height;
            final outgoingDy = slideSign * t * height;
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Transform.translate(
                    offset: Offset(0, outgoingDy),
                    child: IgnorePointer(child: outgoing),
                  ),
                  Transform.translate(
                    offset: Offset(0, incomingDy),
                    child: incoming,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _HomeMonthBody extends StatelessWidget {
  const _HomeMonthBody({
    required this.month,
    required this.income,
    required this.expense,
    required this.highlight,
    required this.highlightLabel,
    required this.balance,
    required this.budgetFen,
    required this.budgetRatio,
    required this.initialLoading,
    required this.transactions,
    required this.categories,
    required this.visibleCount,
    required this.loadingMore,
    required this.loadMoreFailed,
    required this.pullEnabled,
    required this.selecting,
    required this.selectedIds,
    required this.onToggle,
    required this.onLoadMore,
    required this.onNextMonth,
    required this.onPreviousMonth,
    required this.onOpen,
    required this.onDelete,
    required this.onRetrySummary,
    required this.onRetryTransactions,
    this.summaryError,
  });

  final DateTime month;
  final Money income;
  final Money expense;
  final Money highlight;
  final String highlightLabel;
  final Money balance;
  final int budgetFen;
  final double budgetRatio;
  final bool initialLoading;
  final AsyncValue<List<LedgerTransaction>> transactions;
  final List<Category> categories;
  final int visibleCount;
  final bool loadingMore;
  final bool loadMoreFailed;
  final bool pullEnabled;
  final bool selecting;
  final Set<String> selectedIds;
  final ValueChanged<LedgerTransaction> onToggle;
  final Future<void> Function(int total) onLoadMore;
  final VoidCallback onNextMonth;
  final VoidCallback onPreviousMonth;
  final ValueChanged<LedgerTransaction> onOpen;
  final ValueChanged<LedgerTransaction> onDelete;
  final VoidCallback onRetrySummary;
  final VoidCallback onRetryTransactions;
  final String? summaryError;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            children: [
              if (summaryError != null)
                AppError(message: summaryError!, onRetry: onRetrySummary)
              else if (initialLoading)
                const HomeHeroSkeleton()
              else
                _HomeSummaryCard(
                  balance: balance,
                  income: income,
                  expense: expense,
                  highlightLabel: highlightLabel,
                  highlight: highlight,
                ),
              if (budgetFen > 0 && !initialLoading && summaryError == null) ...[
                const SizedBox(height: 14),
                _HomeBudgetCard(
                  expense: expense,
                  budgetFen: budgetFen,
                  budgetRatio: budgetRatio,
                ),
              ],
            ],
          ),
        ),
        Expanded(child: _buildTransactions(context)),
      ],
    );
  }

  Widget _buildTransactions(BuildContext context) {
    if (transactions.hasError && !transactions.hasValue) {
      return AppError(
        message: '${transactions.error}',
        onRetry: onRetryTransactions,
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

    final previousMonth = DateTime(month.year, month.month - 1);
    final nextMonth = DateTime(month.year, month.month + 1);
    final selected = DateTime(month.year, month.month);
    final canGoPrevious = !clampSelectableMonth(previousMonth).isAtSameMomentAs(
      selected,
    );
    final canGoNext = !clampSelectableMonth(nextMonth).isAtSameMomentAs(
      selected,
    );
    final reachedEnd = monthItems.isEmpty || visibleCount >= monthItems.length;

    return _HomeMonthPull(
      enabled: pullEnabled,
      canGoNext: canGoNext,
      canGoPrevious: canGoPrevious,
      bottomEnabled: reachedEnd && !loadingMore,
      onNextMonth: onNextMonth,
      onPreviousMonth: onPreviousMonth,
      child: monthItems.isEmpty
          ? ListView(
              physics: const ClampingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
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
              items: monthItems.take(visibleCount).toList(),
              total: monthItems.length,
              categories: categories,
              loadingMore: loadingMore,
              loadMoreFailed: loadMoreFailed,
              selecting: selecting,
              selectedIds: selectedIds,
              onLoadMore: () => onLoadMore(monthItems.length),
              onRetryMore: () => onLoadMore(monthItems.length),
              onOpen: onOpen,
              onDelete: onDelete,
              onToggle: onToggle,
            ),
    );
  }
}

class _HomeSummaryCard extends StatelessWidget {
  const _HomeSummaryCard({
    required this.balance,
    required this.income,
    required this.expense,
    required this.highlightLabel,
    required this.highlight,
  });

  final Money balance;
  final Money income;
  final Money expense;
  final String highlightLabel;
  final Money highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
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
                  label: highlightLabel,
                  value: highlight.formatYuan(withSymbol: false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeBudgetCard extends StatelessWidget {
  const _HomeBudgetCard({
    required this.expense,
    required this.budgetFen,
    required this.budgetRatio,
  });

  final Money expense;
  final int budgetFen;
  final double budgetRatio;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              color: budgetRatio >= 1 ? AppTheme.expense : AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeMonthPull extends StatefulWidget {
  const _HomeMonthPull({
    required this.enabled,
    required this.canGoNext,
    required this.canGoPrevious,
    required this.bottomEnabled,
    required this.onNextMonth,
    required this.onPreviousMonth,
    required this.child,
  });

  final bool enabled;
  final bool canGoNext;
  final bool canGoPrevious;
  final bool bottomEnabled;
  final VoidCallback onNextMonth;
  final VoidCallback onPreviousMonth;
  final Widget child;

  @override
  State<_HomeMonthPull> createState() => _HomeMonthPullState();
}

class _HomeMonthPullState extends State<_HomeMonthPull>
    with SingleTickerProviderStateMixin {
  static const _trigger = 72.0;
  static const _maxDrag = 112.0;

  late final AnimationController _reset;
  double _topDrag = 0;
  double _bottomDrag = 0;
  double _resetTopFrom = 0;
  double _resetBottomFrom = 0;
  bool _topDragging = false;
  bool _bottomDragging = false;
  bool _armedHaptic = false;
  bool _pointerDown = false;
  ScrollMetrics? _metrics;

  @override
  void initState() {
    super.initState();
    _reset = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(_onResetTick);
  }

  @override
  void dispose() {
    _reset.dispose();
    super.dispose();
  }

  void _onResetTick() {
    final t = Curves.easeOutCubic.transform(_reset.value);
    setState(() {
      _topDrag = _resetTopFrom * (1 - t);
      _bottomDrag = _resetBottomFrom * (1 - t);
    });
  }

  bool get _topArmed => widget.canGoNext && _topDrag >= _trigger;
  bool get _bottomArmed =>
      widget.canGoPrevious && widget.bottomEnabled && _bottomDrag >= _trigger;

  String get _topLabel {
    if (!widget.canGoNext) return '已经是最新月份';
    return _topArmed ? '松开可查看下个月' : '下拉查看下个月';
  }

  String get _bottomLabel {
    if (!widget.canGoPrevious) return '已经是最早月份';
    return _bottomArmed ? '松开可查看上个月' : '继续下拉查看上个月';
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    _metrics = notification.metrics;

    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _topDragging = notification.metrics.pixels <= 0.5;
      _bottomDragging =
          widget.bottomEnabled &&
          notification.metrics.pixels >=
              notification.metrics.maxScrollExtent - 0.5;
      _armedHaptic = false;
    }

    if (notification is ScrollEndNotification &&
        !_pointerDown &&
        !_reset.isAnimating) {
      _resetPull();
    }
    return false;
  }

  bool _onScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    _metrics = notification.metrics;
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    if (_reset.isAnimating) _reset.stop();
    _pointerDown = true;
    final metrics = _metrics;
    _topDragging = metrics == null || metrics.pixels <= 0.5;
    _bottomDragging =
        widget.bottomEnabled &&
        metrics != null &&
        metrics.pixels >= metrics.maxScrollExtent - 0.5;
    _armedHaptic = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!widget.enabled || !_pointerDown) return;
    final metrics = _metrics;
    final dy = event.delta.dy;

    if (_bottomDrag > 0) {
      _applyBottom(_bottomDrag - dy);
      return;
    }

    if (_topDrag > 0) {
      _applyTop(_topDrag + dy);
      return;
    }

    if (_topDragging &&
        (metrics == null || metrics.pixels <= 0.5) &&
        dy > 0) {
      _applyTop(_topDrag + dy);
      return;
    }

    final atBottom =
        metrics != null && metrics.pixels >= metrics.maxScrollExtent - 0.5;
    if (widget.bottomEnabled && _bottomDragging && atBottom && dy < 0) {
      _applyBottom(_bottomDrag - dy);
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (!_pointerDown) return;
    _pointerDown = false;
    final goNext = widget.enabled && _topArmed;
    final goPrevious = widget.enabled && _bottomArmed;
    if (goNext) {
      _resetPull();
      widget.onNextMonth();
    } else if (goPrevious) {
      _resetPull();
      widget.onPreviousMonth();
    } else {
      _animateReset();
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _pointerDown = false;
    _animateReset();
  }

  void _animateReset() {
    _topDragging = false;
    _bottomDragging = false;
    if (_topDrag <= 0 && _bottomDrag <= 0) {
      _resetPull();
      return;
    }
    _resetTopFrom = _topDrag;
    _resetBottomFrom = _bottomDrag;
    _reset.forward(from: 0);
  }

  void _resetPull() {
    if (_reset.isAnimating) _reset.stop();
    _topDragging = false;
    _bottomDragging = false;
    _applyTop(0);
    _applyBottom(0);
  }

  void _applyTop(double value) {
    final next = value.clamp(0.0, _maxDrag);
    _maybeHaptic(widget.canGoNext && next >= _trigger);
    if (next == _topDrag) return;
    setState(() => _topDrag = next);
  }

  void _applyBottom(double value) {
    final next = value.clamp(0.0, _maxDrag);
    _maybeHaptic(
      widget.canGoPrevious && widget.bottomEnabled && next >= _trigger,
    );
    if (next == _bottomDrag) return;
    setState(() => _bottomDrag = next);
  }

  void _maybeHaptic(bool armed) {
    if (armed && !_armedHaptic) {
      _armedHaptic = true;
      HapticFeedback.selectionClick();
    }
    if (!armed) _armedHaptic = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _onScrollMetrics,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ClipRect(
            child: Stack(
              children: [
                if (_topDrag > 0)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: _topDrag,
                    child: _MonthPullHint(label: _topLabel),
                  ),
                Transform.translate(
                  offset: Offset(0, _topDrag - _bottomDrag),
                  child: widget.child,
                ),
                if (_bottomDrag > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: MediaQuery.paddingOf(context).bottom + 96,
                    height: _bottomDrag,
                    child: _MonthPullHint(label: _bottomLabel),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthPullHint extends StatelessWidget {
  const _MonthPullHint({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Semantics(
          liveRegion: true,
          label: label,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.secondary,
            ),
          ),
        ),
      ),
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
    required this.selecting,
    required this.selectedIds,
    required this.onLoadMore,
    required this.onRetryMore,
    required this.onOpen,
    required this.onDelete,
    required this.onToggle,
  });

  final List<LedgerTransaction> items;
  final int total;
  final List<Category> categories;
  final bool loadingMore;
  final bool loadMoreFailed;
  final bool selecting;
  final Set<String> selectedIds;
  final VoidCallback onLoadMore;
  final VoidCallback onRetryMore;
  final ValueChanged<LedgerTransaction> onOpen;
  final ValueChanged<LedgerTransaction> onDelete;
  final ValueChanged<LedgerTransaction> onToggle;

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
        physics: const ClampingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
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
                    selecting: selecting,
                    selected: selectedIds.contains(tx.id),
                    onTap: () => selecting ? onToggle(tx) : onOpen(tx),
                    onDelete: selecting ? null : () => onDelete(tx),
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

class _HomeHeaderAction extends StatelessWidget {
  const _HomeHeaderAction({
    required this.tooltip,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: AppTheme.primary),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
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

class _HomeNoticeBanner extends StatelessWidget {
  const _HomeNoticeBanner({
    required this.icon,
    required this.text,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppTheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                action,
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
