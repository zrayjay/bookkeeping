import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_type.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../app/widgets/app_widgets.dart';
import '../../../app/theme/account_icon_catalog.dart';
import '../../../app/theme/category_visuals.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/error/app_error.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/recurring_rule.dart';
import '../../domain/ledger/services/transfer_account_policy.dart';
import '../../application/ledger/recurring_commands.dart';

class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider);
    final due =
        ref.watch(dueRecurringBillsProvider).asData?.value ??
        const <RecurringDueItem>[];
    final hideAmounts = ref.watch(privacyHiddenProvider);
    final accounts =
        ref.watch(accountsProvider).asData?.value ?? const <Account>[];
    final categories =
        ref.watch(categoriesProvider).asData?.value ?? const <Category>[];

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('周期账'),
        actions: [
          const PrivacyToggleButton(key: Key('recurring-privacy-toggle')),
          IconButton(
            tooltip: '新增周期账',
            onPressed: () => _edit(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: rules.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppError(
          message: '$error',
          onRetry: () => ref.invalidate(recurringRulesProvider),
        ),
        data: (items) {
          if (items.isEmpty && due.isEmpty) {
            return EmptyState(
              icon: Icons.event_repeat_rounded,
              title: '还没有周期账',
              message: '房租、会员、工资这类固定收支可以设成周期账，到期后确认入账。',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              if (due.isNotEmpty) ...[
                _DueCard(
                  items: due,
                  hideAmounts: hideAmounts,
                  onPostAll: () => _postAll(context, ref),
                  onPost: (item) => _postOne(context, ref, item),
                  onSkip: (item) => _skip(context, ref, item),
                ),
                const SizedBox(height: 16),
              ],
              for (final rule in items) ...[
                _RuleCard(
                  rule: rule,
                  hideAmounts: hideAmounts,
                  accountName: _nameOf(accounts, rule.accountId),
                  categoryName: _categoryName(categories, rule.categoryId),
                  onTap: () => _edit(context, ref, rule: rule),
                  onDelete: () => _delete(context, ref, rule),
                ),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }

  String _nameOf(List<Account> accounts, String id) {
    for (final item in accounts) {
      if (item.id == id) return item.name;
    }
    return '支付方式';
  }

  String _categoryName(List<Category> categories, String id) {
    for (final item in categories) {
      if (item.id == id) return item.name;
    }
    return '分类';
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    RecurringRule? rule,
  }) async {
    final saved = await showAppBottomSheet<bool>(
      context: context,
      builder: (context) => _RecurringEditor(rule: rule),
    );
    if (saved == true) {
      ref.read(ledgerTickProvider.notifier).bump();
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '删除这条周期账？',
      message: '已经入账的账单会保留。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    final result = await ref.read(deleteRecurringRuleProvider).call(rule.id);
    if (!context.mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
  }

  Future<void> _postAll(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(postDueRecurringBillsProvider).call();
    if (!context.mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    showAppToast(
      context,
      '已入账 ${result.requireValue} 笔周期账',
      tone: AppToastTone.success,
    );
  }

  Future<void> _postOne(
    BuildContext context,
    WidgetRef ref,
    RecurringDueItem item,
  ) async {
    final result = await ref
        .read(postDueRecurringBillsProvider)
        .call(ruleId: item.rule.id, dueAt: item.dueAt);
    if (!context.mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    showAppToast(
      context,
      '已入账 ${item.rule.merchant}',
      tone: AppToastTone.success,
    );
  }

  Future<void> _skip(
    BuildContext context,
    WidgetRef ref,
    RecurringDueItem item,
  ) async {
    final result = await ref
        .read(skipDueRecurringBillProvider)
        .call(ruleId: item.rule.id, dueAt: item.dueAt);
    if (!context.mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
  }
}

class _DueCard extends StatelessWidget {
  const _DueCard({
    required this.items,
    required this.hideAmounts,
    required this.onPostAll,
    required this.onPost,
    required this.onSkip,
  });

  final List<RecurringDueItem> items;
  final bool hideAmounts;
  final VoidCallback onPostAll;
  final ValueChanged<RecurringDueItem> onPost;
  final ValueChanged<RecurringDueItem> onSkip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '到期待确认',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(onPressed: onPostAll, child: const Text('全部入账')),
            ],
          ),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.rule.merchant}  ${privacyFen(item.rule.amountFen, hidden: hideAmounts, withSymbol: true)}  ${DateFormat('M月d日').format(item.dueAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => onSkip(item),
                    child: const Text('跳过'),
                  ),
                  TextButton(
                    onPressed: () => onPost(item),
                    child: const Text('入账'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.rule,
    required this.hideAmounts,
    required this.accountName,
    required this.categoryName,
    required this.onTap,
    required this.onDelete,
  });

  final RecurringRule rule;
  final bool hideAmounts;
  final String accountName;
  final String categoryName;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final next = DateFormat('yyyy年M月d日').format(rule.nextDueAt);
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.merchant,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${rule.type.label} · ${rule.frequency.label} · $categoryName · $accountName',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rule.enabled
                          ? '下次 $next${rule.autoPost ? ' · 到期自动入账' : ''}'
                          : '已停用',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                privacyFen(
                  rule.amountFen,
                  hidden: hideAmounts,
                  withSymbol: true,
                ),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: rule.type == TransactionType.income
                      ? AppTheme.income
                      : AppTheme.ink,
                ),
              ),
              IconButton(
                tooltip: '删除',
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecurringEditor extends ConsumerStatefulWidget {
  const _RecurringEditor({this.rule});

  final RecurringRule? rule;

  @override
  ConsumerState<_RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends ConsumerState<_RecurringEditor> {
  late final TextEditingController _amount;
  late final TextEditingController _merchant;
  late final TextEditingController _note;
  late TransactionType _type;
  late RecurringFrequency _frequency;
  late DateTime _startAt;
  late bool _autoPost;
  late bool _enabled;
  String? _accountId;
  String? _counterAccountId;
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _amount = TextEditingController(
      text: rule == null
          ? ''
          : Money.fromFen(rule.amountFen).formatYuan(withSymbol: false),
    );
    _merchant = TextEditingController(text: rule?.merchant ?? '');
    _note = TextEditingController(text: rule?.note ?? '');
    _type = rule?.type ?? TransactionType.expense;
    _frequency = rule?.frequency ?? RecurringFrequency.monthly;
    _startAt = rule?.nextDueAt ?? ref.read(clockProvider).now();
    _autoPost = rule?.autoPost ?? false;
    _enabled = rule?.enabled ?? true;
    _accountId = rule?.accountId;
    _counterAccountId = rule?.counterAccountId;
    _categoryId = rule?.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts =
        ref.watch(accountsProvider).asData?.value ?? const <Account>[];
    final categories =
        (ref.watch(categoriesProvider).asData?.value ?? const <Category>[])
            .where(
              (item) =>
                  item.type ==
                  (_type == TransactionType.income
                      ? TransactionType.income
                      : TransactionType.expense),
            )
            .toList();
    _accountId ??= accounts.isEmpty ? null : accounts.first.id;
    _categoryId ??= categories.isEmpty ? null : categories.first.id;

    return AppSheetScaffold(
      title: widget.rule == null ? '新增周期账' : '编辑周期账',
      scrollable: true,
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中' : '保存'),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final type in [
                TransactionType.expense,
                TransactionType.income,
                TransactionType.transfer,
              ])
                ChoiceChip(
                  label: Text(type.label),
                  selected: _type == type,
                  onSelected: (_) => setState(() {
                    _type = type;
                    _categoryId = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: '金额'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _merchant,
            decoration: const InputDecoration(labelText: '商户或名称'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: '备注，可选'),
          ),
          const SizedBox(height: 12),
          _EditorPicker<String>(
            label: _type == TransactionType.transfer ? '转出方式' : '支付方式',
            value: _accountId,
            labelOf: (id) => _accountName(id),
            onTap: () => _pickAccount(
              title: _type == TransactionType.transfer ? '选择转出方式' : '选择支付方式',
              current: _accountId,
              // 换了转出账户后，原来的转入不能还是它自己。
              onPicked: (value) => setState(() {
                _accountId = value;
                if (_counterAccountId == value) _counterAccountId = null;
              }),
            ),
          ),
          if (_type == TransactionType.transfer) ...[
            const SizedBox(height: 16),
            _EditorPicker<String>(
              label: '转入方式',
              value: _counterAccountId,
              labelOf: (id) => _accountName(id),
              // 当前的转出账户留在转入列表里，但置灰、不能选。
              onTap: () => _pickAccount(
                title: '选择转入方式',
                current: _counterAccountId,
                excludeId: _accountId,
                onPicked: (value) => setState(() => _counterAccountId = value),
              ),
            ),
          ],
          const SizedBox(height: 16),
          _EditorPicker<String>(
            label: '分类',
            value: categories.any((item) => item.id == _categoryId)
                ? _categoryId
                : null,
            labelOf: (id) => _categoryLabel(categories, id),
            onTap: () => _pickCategory(
              onPicked: (value) => setState(() => _categoryId = value),
            ),
          ),
          const SizedBox(height: 16),
          _EditorPicker<RecurringFrequency>(
            label: '重复',
            value: _frequency,
            labelOf: (item) => item.label,
            onTap: () => _pickFrequency(
              onPicked: (value) => setState(() => _frequency = value),
            ),
          ),
          const SizedBox(height: 16),
          _EditorPicker<DateTime>(
            label: widget.rule == null ? '开始日期' : '下次到期',
            value: _startAt,
            labelOf: (value) => DateFormat('yyyy年M月d日').format(value),
            onTap: _pickStart,
          ),
          const SizedBox(height: 20),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('到期自动入账'),
            subtitle: const Text('关闭后，到期会出现在待确认里'),
            value: _autoPost,
            onChanged: (value) => setState(() => _autoPost = value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用'),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: AppTheme.expense),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickStart() async {
    final now = ref.read(clockProvider).now();
    FocusScope.of(context).unfocus();
    final picked = await showDatePickerSheet(
      context,
      current: _startAt,
      firstDate: pickerFirstDate,
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked != null && mounted) setState(() => _startAt = picked);
  }

  /// 从底部弹层里选一个账户。[excludeId] 是当前的转出账户：
  /// 它留在列表里但置灰、不能选（转账不能转给同一个账户）。
  Future<void> _pickAccount({
    required String title,
    required String? current,
    String? excludeId,
    required ValueChanged<String> onPicked,
  }) async {
    final accounts =
        ref.read(accountsProvider).asData?.value ?? const <Account>[];
    FocusScope.of(context).unfocus();
    final picked = await showAppBottomSheet<String>(
      context: context,
      builder: (context) => _OptionSheet<String>(
        title: title,
        current: current,
        options: [
          for (final target in TransferAccountPolicy.instance.targets(
            [...accounts]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
            fromAccountId: excludeId,
          ))
            _SheetOption(
              value: target.account.id,
              label: target.account.name,
              leading: AccountIconBadge(
                account: target.account,
                size: 34,
                iconSize: 17,
              ),
              // 这一行就是当前的转出账户：留在列表里但置灰，不能转给自己。
              blocked: !target.selectable,
            ),
        ],
      ),
    );
    if (picked != null && mounted) onPicked(picked);
  }

  Future<void> _pickCategory({required ValueChanged<String> onPicked}) async {
    final categories = _categoriesOfCurrentType();
    FocusScope.of(context).unfocus();
    final picked = await showAppBottomSheet<String>(
      context: context,
      builder: (context) => _OptionSheet<String>(
        title: '选择分类',
        current: _categoryId,
        options: [
          for (final category in categories)
            _SheetOption(
              value: category.id,
              label: category.name,
              leading: _CategoryIcon(category: category),
            ),
        ],
      ),
    );
    if (picked != null && mounted) onPicked(picked);
  }

  Future<void> _pickFrequency({
    required ValueChanged<RecurringFrequency> onPicked,
  }) async {
    FocusScope.of(context).unfocus();
    final picked = await showAppBottomSheet<RecurringFrequency>(
      context: context,
      builder: (context) => _OptionSheet<RecurringFrequency>(
        title: '选择重复方式',
        current: _frequency,
        options: [
          for (final frequency in RecurringFrequency.values)
            _SheetOption(value: frequency, label: frequency.label),
        ],
      ),
    );
    if (picked != null && mounted) onPicked(picked);
  }

  String _accountName(String id) {
    final accounts =
        ref.read(accountsProvider).asData?.value ?? const <Account>[];
    for (final item in accounts) {
      if (item.id == id) return item.name;
    }
    return '支付方式';
  }

  String _categoryLabel(List<Category> categories, String id) {
    for (final item in categories) {
      if (item.id == id) return item.name;
    }
    return '分类';
  }

  List<Category> _categoriesOfCurrentType() {
    final categories =
        ref.read(categoriesProvider).asData?.value ?? const <Category>[];
    final wanted =
        _type == TransactionType.income
            ? TransactionType.income
            : TransactionType.expense;
    return categories.where((item) => item.type == wanted).toList();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref
        .read(saveRecurringRuleProvider)
        .call(
          SaveRecurringRuleCommand(
            id: widget.rule?.id,
            type: _type,
            amountYuan: _amount.text,
            accountId: _accountId ?? '',
            counterAccountId: _counterAccountId,
            categoryId: _categoryId ?? '',
            merchant: _merchant.text,
            note: _note.text,
            frequency: _frequency,
            startAt: _startAt,
            autoPost: _autoPost,
            enabled: _enabled,
          ),
        );
    if (!mounted) return;
    if (result.isFailure) {
      setState(() {
        _saving = false;
        _error = result.failure.message;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }
}

/// 编辑表单里的一行「点开选择」：上面字段名，下面当前值。
/// 外观和输入框一致（同圆角、同边框），字号跟随正文。
class _EditorPicker<T> extends StatelessWidget {
  const _EditorPicker({
    required this.label,
    required this.value,
    required this.labelOf,
    required this.onTap,
  });

  final String label;
  final T? value;
  final String Function(T value) labelOf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = value == null ? '' : labelOf(value as T);
    final placeholder = text.isEmpty;
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppType.captionStyle(
                        color: AppTheme.secondary,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      placeholder ? '请选择' : text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyStyle(
                        color: placeholder ? AppTheme.muted : AppTheme.ink,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: AppTheme.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetOption<T> {
  const _SheetOption({
    required this.value,
    required this.label,
    this.leading,
    this.blocked = false,
  });

  final T value;
  final String label;
  final Widget? leading;

  /// 留在列表里但置灰、点不动。
  final bool blocked;
}

/// 选项列表弹层：沿用 App 里「选支付方式 / 选分类」的列表样式。
class _OptionSheet<T> extends StatelessWidget {
  const _OptionSheet({
    required this.title,
    required this.current,
    required this.options,
  });

  final String title;
  final T? current;
  final List<_SheetOption<T>> options;

  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: title,
      scrollable: true,
      child: Column(
        children: [
          for (final option in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              minLeadingWidth: 4,
              minVerticalPadding: 8,
              // 没有图标的选项不留缩进，文字与弹层左边缘对齐。
              // 置灰的选项连图标一起变淡。
              leading: option.leading == null
                  ? const SizedBox(width: 0, height: 34)
                  : Opacity(
                      opacity: option.blocked ? 0.35 : 1,
                      child: option.leading,
                    ),
              horizontalTitleGap: option.leading == null ? 0 : 12,
              title: Text(
                option.label,
                style: AppType.bodyStyle(
                  weight: FontWeight.w500,
                  color: option.blocked ? AppTheme.muted : AppTheme.ink,
                ),
              ),
              trailing: option.value == current
                  ? const Icon(Icons.check_rounded, size: 20, color: AppTheme.primary)
                  : null,
              enabled: !option.blocked,
              onTap: option.blocked
                  ? null
                  : () => Navigator.of(context).pop(option.value),
            ),
        ],
      ),
    );
  }
}

class _CategoryIcon extends StatelessWidget {
  const _CategoryIcon({required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    final visual = categoryVisual(category.id, iconKey: category.iconKey);
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: visual.tint.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(visual.icon, size: 18, color: visual.tint),
      ),
    );
  }
}
