import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/category_visuals.dart';
import '../../app/widgets/app_widgets.dart';
import '../../application/ledger/ledger_commands.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/page_loading.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../settings/accounts_page.dart';
import '../settings/categories_page.dart';

class RecordPage extends ConsumerStatefulWidget {
  const RecordPage({super.key, this.transaction});

  final LedgerTransaction? transaction;

  @override
  ConsumerState<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends ConsumerState<RecordPage> {
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  final _note = TextEditingController();
  TransactionType _type = TransactionType.expense;
  String? _accountId;
  String? _counterAccountId;
  String? _categoryId;
  late DateTime _occurredAt;
  String? _error;
  bool _saving = false;

  bool get _editing => widget.transaction != null;

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    _occurredAt = tx?.occurredAt ?? DateTime.now();
    if (tx == null) return;
    _amount.text = tx.amount.formatYuan(withSymbol: false);
    _merchant.text = tx.merchant == '未填写商户' ? '' : tx.merchant;
    _note.text = tx.note;
    _type = tx.type;
    _accountId = tx.accountId;
    _counterAccountId = tx.counterAccountId;
    _categoryId = tx.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _occurredAt.isAfter(today) ? today : _occurredAt;
    final picked = await showDatePickerSheet(
      context,
      current: initial,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
        _occurredAt.second,
      );
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final accounts = ref.read(accountsProvider).value ?? [];
      final remaining = (ref.read(categoriesProvider).value ?? [])
          .where(
            (item) => _type == TransactionType.income
                ? item.type == TransactionType.income
                : item.type == TransactionType.expense,
          )
          .toList();
      final categoryId =
          _categoryId ?? (remaining.isEmpty ? null : remaining.first.id);
      final accountId =
          _accountId ?? (accounts.isEmpty ? null : accounts.first.id);
      if (accountId == null) {
        setState(() => _error = '请选择支付方式');
        return;
      }
      if (categoryId == null) {
        setState(() => _error = '请选择分类');
        return;
      }
      if (_type == TransactionType.transfer &&
          (_counterAccountId == null || _counterAccountId == accountId)) {
        setState(() => _error = '转账需要选择不同的转入方式');
        return;
      }
      final editing = widget.transaction;
      final result = editing == null
          ? await ref
                .read(addManualEntryProvider)
                .call(
                  AddManualEntryCommand(
                    type: _type,
                    amountYuan: _amount.text,
                    accountId: accountId,
                    counterAccountId: _type == TransactionType.transfer
                        ? _counterAccountId
                        : null,
                    categoryId: categoryId,
                    merchant: _merchant.text,
                    note: _note.text,
                    occurredAt: _occurredAt,
                  ),
                )
          : await ref
                .read(updateTransactionProvider)
                .call(
                  UpdateTransactionCommand(
                    id: editing.id,
                    type: editing.type,
                    amountYuan: _amount.text,
                    accountId: accountId,
                    counterAccountId: editing.type == TransactionType.transfer
                        ? _counterAccountId
                        : null,
                    categoryId: categoryId,
                    merchant: _merchant.text,
                    note: _note.text,
                    occurredAt: _occurredAt,
                  ),
                );
      if (!mounted) return;
      if (result.isSuccess) {
        ref.read(ledgerTickProvider.notifier).bump();
        Navigator.of(context).pop();
        return;
      }
      setState(() => _error = result.failure.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '保存失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final accounts = accountsAsync.value ?? [];
    final categories = (categoriesAsync.value ?? [])
        .where(
          (item) => _type == TransactionType.income
              ? item.type == TransactionType.income
              : item.type == TransactionType.expense,
        )
        .toList();
    final metaLoading = !accountsAsync.hasValue || !categoriesAsync.hasValue;
    if (_accountId == null || accounts.every((item) => item.id != _accountId)) {
      _accountId = accounts.isEmpty ? null : accounts.first.id;
    }
    if (_categoryId == null ||
        categories.every((item) => item.id != _categoryId)) {
      _categoryId = categories.isEmpty ? null : categories.first.id;
    }

    Future<void> addCategory() async {
      final created = await showCategoryEditor(context: context, type: _type);
      if (created == null || !mounted) return;
      ref.read(ledgerTickProvider.notifier).bump();
      setState(() => _categoryId = created.id);
    }

    Future<void> addAccount() async {
      final created = await showAccountEditor(context: context);
      if (created == null || !mounted) return;
      ref.read(ledgerTickProvider.notifier).bump();
      setState(() => _accountId = created.id);
    }

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: Text(_editing ? '修改账单' : '记一笔')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              children: [
                if (!_editing)
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _TypeTab(
                          label: '支出',
                          selected: _type == TransactionType.expense,
                          onTap: () => setState(() {
                            _type = TransactionType.expense;
                            _categoryId = null;
                          }),
                        ),
                        _TypeTab(
                          label: '收入',
                          selected: _type == TransactionType.income,
                          onTap: () => setState(() {
                            _type = TransactionType.income;
                            _categoryId = null;
                          }),
                        ),
                        _TypeTab(
                          label: '转账',
                          selected: _type == TransactionType.transfer,
                          onTap: () => setState(() {
                            _type = TransactionType.transfer;
                            _categoryId = null;
                          }),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '类型：${_type.label}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.secondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _amount,
                  autofocus: !_editing,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: Theme.of(context).textTheme.displaySmall,
                  decoration: const InputDecoration(
                    labelText: '金额',
                    prefixText: '¥  ',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _merchant,
                  decoration: const InputDecoration(labelText: '商户或来源，可不填'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  decoration: const InputDecoration(labelText: '备注，可不填'),
                ),
                const SizedBox(height: 12),
                Material(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(16),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: '日期',
                        suffixIcon: Icon(
                          Icons.calendar_today_rounded,
                          size: 18,
                        ),
                      ),
                      child: Text(
                        DateFormat('yyyy-MM-dd').format(_occurredAt),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text(
                      '分类',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: metaLoading
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const CategoriesPage(),
                                ),
                              );
                            },
                      child: const Text('管理'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (metaLoading)
                  const SheetLoading(height: 128)
                else
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.22,
                    children: [
                      ...categories.map((item) {
                        final visual = categoryVisual(
                          item.id,
                          iconKey: item.iconKey,
                        );
                        final selected = _categoryId == item.id;
                        return InkWell(
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            setState(() => _categoryId = item.id);
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppTheme.primarySoft
                                  : AppTheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? AppTheme.primary
                                    : AppTheme.line,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(visual.icon, color: visual.tint),
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      InkWell(
                        onTap: () {
                          FocusScope.of(context).unfocus();
                          addCategory();
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.line),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_rounded, color: AppTheme.primary),
                              SizedBox(height: 6),
                              Text(
                                '新增',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text(
                      '支付方式',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: metaLoading
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AccountsPage(),
                                ),
                              );
                            },
                      child: const Text('管理'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...accounts.map(
                      (item) => ChoiceChip(
                        label: Text(item.name),
                        selected: _accountId == item.id,
                        onSelected: (_) => setState(() => _accountId = item.id),
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      label: const Text(
                        '新增',
                        style: TextStyle(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: metaLoading
                          ? null
                          : () {
                              FocusScope.of(context).unfocus();
                              addAccount();
                            },
                    ),
                  ],
                ),
                if (_type == TransactionType.transfer) ...[
                  const SizedBox(height: 20),
                  const Text(
                    '转入方式',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ...accounts.map(
                        (item) => ChoiceChip(
                          label: Text(item.name),
                          selected: _counterAccountId == item.id,
                          onSelected: (_) =>
                              setState(() => _counterAccountId = item.id),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.expense),
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: AppButton(
                  label: _editing ? '保存修改' : '保存',
                  filled: true,
                  expand: true,
                  loading: _saving,
                  onPressed: _saving || metaLoading ? null : _save,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeTab extends StatelessWidget {
  const _TypeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppTheme.secondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
