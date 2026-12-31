import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../app/widgets/app_widgets.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/entities/transaction_query.dart';
import '../record/record_page.dart';
import 'actions/ledger_batch_actions.dart';
import 'import_history_page.dart';
import 'query/ledger_query_session.dart';
import 'selection/ledger_selection.dart';
import 'widgets/ledger_filter_bar.dart';
import 'widgets/ledger_grouped_list.dart';
import 'widgets/ledger_selection_bar.dart';

class LedgerManagePage extends ConsumerStatefulWidget {
  const LedgerManagePage({
    super.key,
    this.initialMonth,
    this.initialTimeScope = TransactionTimeScope.all,
    this.initialImportBatchId,
  });

  final DateTime? initialMonth;
  final TransactionTimeScope initialTimeScope;
  final String? initialImportBatchId;

  @override
  ConsumerState<LedgerManagePage> createState() => _LedgerManagePageState();
}

class _LedgerManagePageState extends ConsumerState<LedgerManagePage> {
  final _keyword = TextEditingController();
  final _minAmount = TextEditingController();
  final _maxAmount = TextEditingController();
  late final LedgerQuerySession _session;
  final _selection = LedgerSelection();
  final _coordinator = const LedgerBatchCoordinator();

  @override
  void initState() {
    super.initState();
    final month = widget.initialMonth;
    _session = LedgerQuerySession(
      initialQuery: TransactionQuery(
        timeScope: widget.initialImportBatchId == null
            ? (month == null
                  ? widget.initialTimeScope
                  : TransactionTimeScope.month)
            : TransactionTimeScope.all,
        month: month,
        importBatchId: widget.initialImportBatchId,
      ),
    );
  }

  @override
  void dispose() {
    _keyword.dispose();
    _minAmount.dispose();
    _maxAmount.dispose();
    super.dispose();
  }

  TransactionQuery get _query =>
      _session.query.copyWith(keyword: _keyword.text);

  void _updateQuery(TransactionQuery next) {
    setState(() {
      _session.replace(next);
    });
  }

  Future<void> _runAction(
    LedgerBatchAction action,
    List<LedgerTransaction> items,
  ) async {
    final changed = await _coordinator.execute(
      action: action,
      context: context,
      ref: ref,
      items: _selection.selectedOf(items),
    );
    if (changed && mounted) {
      setState(_selection.exit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final accounts = ref.watch(accountsProvider);
    final currentItems = _currentItems(transactions, categories);

    return PopScope(
      canPop: !_selection.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selection.active) {
          setState(_selection.exit);
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.canvas,
        appBar: AppBar(
          title: Text(
            _selection.active
                ? '已选 ${_selection.count} 笔'
                : (widget.initialImportBatchId == null ? '账单整理' : '本次导入'),
          ),
          actions: [
            if (!_selection.active)
              const PrivacyToggleButton(key: Key('manage-privacy-toggle')),
            if (!_selection.active)
              IconButton(
                tooltip: '导入记录',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ImportHistoryPage(),
                    ),
                  );
                },
                icon: const Icon(Icons.history_rounded),
              ),
            if (_selection.active) ...[
              TextButton(
                onPressed: () => setState(() {
                  _selection.selectAll(currentItems.map((item) => item.id));
                }),
                child: const Text('全选'),
              ),
              TextButton(
                onPressed: () => setState(_selection.exit),
                child: const Text('取消'),
              ),
            ] else
              TextButton(
                onPressed: () {
                  if (currentItems.isEmpty) {
                    showAppToast(context, '没有可选择的账单');
                    return;
                  }
                  setState(_selection.enter);
                },
                child: const Text('选择'),
              ),
          ],
        ),
        body: _buildBody(transactions, categories, accounts),
        bottomNavigationBar: _selection.active
            ? LedgerSelectionBar(
                selectedCount: _selection.count,
                busy: false,
                onDelete: () =>
                    _runAction(const DeleteLedgerBatchAction(), currentItems),
                onRecategorize: () => _runAction(
                  RecategorizeLedgerBatchAction(
                    categories: categories.value ?? const [],
                  ),
                  currentItems,
                ),
                onReaccount: () => _runAction(
                  ReaccountLedgerBatchAction(
                    accounts: accounts.value ?? const [],
                  ),
                  currentItems,
                ),
              )
            : null,
      ),
    );
  }

  List<LedgerTransaction> _currentItems(
    AsyncValue<List<LedgerTransaction>> transactions,
    AsyncValue<List<Category>> categories,
  ) {
    if (!transactions.hasValue) return const [];
    final session = LedgerQuerySession(initialQuery: _query);
    final now = ref.read(clockProvider).now();
    final invalid = session.validate(now);
    if (invalid != null) return const [];
    return session
        .apply(
          transactions: transactions.requireValue,
          categories: categories.value ?? const <Category>[],
          now: now,
        )
        .items;
  }

  Widget _buildBody(
    AsyncValue<List<LedgerTransaction>> transactions,
    AsyncValue<List<Category>> categories,
    AsyncValue<List<Account>> accounts,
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

    final session = LedgerQuerySession(initialQuery: _query);
    final now = ref.read(clockProvider).now();
    final invalid = session.validate(now);
    final result = invalid == null
        ? session.apply(
            transactions: transactions.requireValue,
            categories: categories.value ?? const [],
            now: now,
          )
        : null;
    if (result != null) {
      final visibleIds = result.items.map((item) => item.id).toSet();
      if (_selection.ids.any((id) => !visibleIds.contains(id))) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _selection.retainVisible(visibleIds));
        });
      }
    }

    return Column(
      children: [
        LedgerFilterBar(
          keywordController: _keyword,
          query: _session.query,
          categories: categories.value ?? const [],
          accounts: accounts.value ?? const [],
          resultLabel:
              invalid?.message ??
              '共 ${result!.count} 笔  支出 ${privacyYuan(result.expense, hidden: ref.watch(privacyHiddenProvider))}  收入 ${privacyYuan(result.income, hidden: ref.watch(privacyHiddenProvider))}',
          onKeywordChanged: (_) => setState(() {}),
          onTimeScopeSelected: (index) async {
            if (index == 2) {
              await _pickCustomRange();
              return;
            }
            _updateQuery(
              _session.query.copyWith(
                timeScope: index == 0
                    ? TransactionTimeScope.month
                    : TransactionTimeScope.all,
                month: widget.initialMonth ?? ref.read(selectedMonthProvider),
              ),
            );
          },
          onPickType: _pickType,
          onPickCategory: () => _pickCategory(categories.value ?? const []),
          onPickAccount: () => _pickAccount(accounts.value ?? const []),
          onPickSource: _pickSource,
          onPickAmount: _editAmount,
          onClear: () {
            _keyword.clear();
            _minAmount.clear();
            _maxAmount.clear();
            _updateQuery(
              TransactionQuery(
                timeScope: widget.initialMonth == null
                    ? TransactionTimeScope.all
                    : TransactionTimeScope.month,
                month: widget.initialMonth,
              ),
            );
          },
        ),
        Expanded(
          child: invalid != null
              ? Center(child: Text(invalid.message))
              : result!.items.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 48),
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: '没有符合条件的账单',
                      message: '换个关键词或清除筛选后再试。',
                    ),
                  ],
                )
              : LedgerGroupedList(
                  items: result.items,
                  categories: categories.value ?? const [],
                  selecting: _selection.active,
                  selectedIds: _selection.ids,
                  onToggle: (tx) => setState(() => _selection.toggle(tx.id)),
                  onOpen: (tx) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RecordPage(transaction: tx),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _pickCustomRange() async {
    final now = ref.read(clockProvider).now();
    final last = DateTime(now.year, now.month, now.day);
    // 最早从第一笔账所在的月份起；还没有账时，从滚轮的起点起。
    final earliest = ref.read(earliestMonthProvider);
    final first = earliest == null
        ? pickerFirstDate
        : DateTime(earliest.year, earliest.month);
    final picked = await showDateRangePickerSheet(
      context,
      from: _session.query.from ?? last,
      to: _session.query.to ?? last,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    _updateQuery(
      _session.query.copyWith(
        timeScope: TransactionTimeScope.custom,
        from: picked.from,
        to: picked.to,
      ),
    );
  }

  Future<void> _pickType() async {
    final picked = await showAppActionSheet<String>(
      context: context,
      title: '类型',
      items: [
        const AppActionSheetItem(value: '', label: '全部类型'),
        for (final type in TransactionType.values)
          AppActionSheetItem(
            value: type.name,
            label: type.label,
            selected: _session.query.type == type,
          ),
      ],
    );
    if (picked == null) return;
    _updateQuery(
      _session.query.copyWith(
        type: picked.isEmpty ? null : TransactionType.values.byName(picked),
        categoryId: null,
      ),
    );
  }

  Future<void> _pickCategory(List<Category> categories) async {
    final type = _session.query.type;
    final options = [
      for (final category in categories)
        if (type == null || category.type == categoryTypeFor(type)) category,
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
            selected: _session.query.categoryId == category.id,
          ),
      ],
    );
    if (picked == null) return;
    _updateQuery(
      _session.query.copyWith(categoryId: picked.isEmpty ? null : picked),
    );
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
            selected: _session.query.accountId == account.id,
          ),
      ],
    );
    if (picked == null) return;
    _updateQuery(
      _session.query.copyWith(accountId: picked.isEmpty ? null : picked),
    );
  }

  Future<void> _pickSource() async {
    final picked = await showAppActionSheet<String>(
      context: context,
      title: '来源',
      items: [
        const AppActionSheetItem(value: '', label: '全部来源'),
        for (final source in EntrySource.values)
          AppActionSheetItem(
            value: source.name,
            label: source.label,
            selected: _session.query.source == source,
          ),
      ],
    );
    if (picked == null) return;
    _updateQuery(
      _session.query.copyWith(
        source: picked.isEmpty ? null : EntrySource.values.byName(picked),
      ),
    );
  }

  Future<void> _editAmount() async {
    await showAppBottomSheet<void>(
      context: context,
      builder: (context) => AppSheetScaffold(
        title: '金额范围',
        child: Column(
          children: [
            TextField(
              controller: _minAmount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: '最低金额'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _maxAmount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: '最高金额'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  int? parseFen(String raw) {
                    if (raw.trim().isEmpty) return null;
                    final parsed = Money.parseYuan(raw);
                    if (parsed.isFailure) return null;
                    return parsed.requireValue.fen.abs();
                  }

                  final minRaw = _minAmount.text.trim();
                  final maxRaw = _maxAmount.text.trim();
                  if ((minRaw.isNotEmpty && parseFen(minRaw) == null) ||
                      (maxRaw.isNotEmpty && parseFen(maxRaw) == null)) {
                    showAppToast(context, '请输入有效金额', tone: AppToastTone.error);
                    return;
                  }

                  Navigator.of(context).pop();
                  _updateQuery(
                    _session.query.copyWith(
                      minFen: parseFen(minRaw),
                      maxFen: parseFen(maxRaw),
                    ),
                  );
                },
                child: const Text('确定'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
