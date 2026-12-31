import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/category_visuals.dart';
import '../../app/widgets/account_choice_chip.dart';
import '../../app/widgets/app_widgets.dart';
import '../../app/widgets/glass_segmented_tabs.dart';
import '../../application/ledger/ledger_commands.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/page_loading.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/services/transfer_account_policy.dart';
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

  void _selectType(TransactionType type) {
    if (_type == type) return;
    setState(() {
      final nextIncome = type == TransactionType.income;
      final currentIncome = _type == TransactionType.income;
      _type = type;
      _error = null;
      if (nextIncome != currentIncome) {
        _categoryId = null;
      }
      if (type != TransactionType.transfer) {
        _counterAccountId = null;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _occurredAt.isAfter(today) ? today : _occurredAt;
    final picked = await showDatePickerSheet(
      context,
      current: initial,
      firstDate: pickerFirstDate,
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
      final categoryId = _categoryId;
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
    final categoryValid =
        _categoryId != null && categories.any((item) => item.id == _categoryId);
    if (categoriesAsync.hasValue && !categoryValid) {
      _categoryId =
          !_editing && categories.isNotEmpty ? categories.first.id : null;
    }

    Future<void> addCategory() async {
      final created = await showCategoryEditor(
        context: context,
        type: _type == TransactionType.income
            ? TransactionType.income
            : TransactionType.expense,
      );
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
                GlassSegmentedTabs(
                  labels: [
                    '支出',
                    '收入',
                    '转账',
                    if (_editing &&
                        widget.transaction!.type == TransactionType.refund)
                      '退款',
                  ],
                  selectedIndex: switch (_type) {
                    TransactionType.expense => 0,
                    TransactionType.income => 1,
                    TransactionType.transfer => 2,
                    TransactionType.refund => 3,
                  },
                  onSelect: (index) {
                    const types = [
                      TransactionType.expense,
                      TransactionType.income,
                      TransactionType.transfer,
                      TransactionType.refund,
                    ];
                    _selectType(types[index]);
                  },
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
                        avatar: accountIconGlyph(item, size: 18),
                        label: Text(item.name),
                        selected: _accountId == item.id,
                        onSelected: (_) => setState(() {
                          _accountId = item.id;
                          // 换了转出账户后，原来的转入不能还是它自己。
                          if (_counterAccountId == item.id) {
                            _counterAccountId = null;
                          }
                        }),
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
                      for (final target in TransferAccountPolicy.instance.targets(
                        accounts,
                        fromAccountId: _accountId,
                      ))
                        AccountChoiceChip(
                          account: target.account,
                          selected: _counterAccountId == target.account.id,
                          blocked: !target.selectable,
                          onSelected: (_) => setState(
                            () => _counterAccountId = target.account.id,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: const TextStyle(color: AppTheme.expense),
                    ),
                    const SizedBox(height: 8),
                  ],
                  AppButton(
                    label: _editing ? '保存修改' : '保存',
                    filled: true,
                    expand: true,
                    loading: _saving,
                    onPressed: _saving || metaLoading ? null : _save,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

