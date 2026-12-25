import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/skeleton_loading.dart';
import '../../domain/ledger/entities/account.dart';

class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});

  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  List<Account>? _draftOrder;

  Future<void> _add() async {
    final created = await showAccountEditor(context: context);
    if (created != null && mounted) {
      ref.read(ledgerTickProvider.notifier).bump();
    }
  }

  List<Account> _visibleAccounts(List<Account> all) {
    final items = List<Account>.of(all)..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final draft = _draftOrder;
    if (draft == null || draft.length != items.length) {
      return items;
    }
    final ids = items.map((item) => item.id).toSet();
    if (draft.any((item) => !ids.contains(item.id))) {
      return items;
    }
    return draft;
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final accounts = ref.read(accountsProvider).asData?.value;
    if (accounts == null) return;
    final items = List<Account>.of(_visibleAccounts(accounts));
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;
    final moved = items.removeAt(oldIndex);
    items.insert(newIndex, moved);
    setState(() => _draftOrder = items);
    final result = await ref.read(reorderAccountsProvider).call(items.map((item) => item.id).toList());
    if (!mounted) return;
    if (result.isFailure) {
      setState(() => _draftOrder = null);
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    setState(() => _draftOrder = null);
  }

  Future<void> _openActions(Account account) async {
    final action = await showAppActionSheet<String>(
      context: context,
      title: account.name,
      items: const [
        AppActionSheetItem(value: 'rename', label: '重命名', icon: Icons.edit_rounded),
        AppActionSheetItem(value: 'delete', label: '删除', icon: Icons.delete_outline_rounded, destructive: true),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'rename':
        final updated = await showAccountEditor(context: context, account: account);
        if (updated != null && mounted) {
          ref.read(ledgerTickProvider.notifier).bump();
        }
      case 'delete':
        await _delete(account);
    }
  }

  Future<void> _delete(Account account) async {
    final usage = await ref.read(ledgerRepositoryProvider).countAccountUsage(account.id);
    if (!mounted) return;
    final message = usage > 0
        ? '删除后，已有的 $usage 笔记录会改到其他支付方式。'
        : '删除后，记账时将不再出现这个支付方式。';
    await showAppConfirmDialog(
      context: context,
      title: '删除「${account.name}」？',
      message: message,
      confirmLabel: '删除',
      destructive: true,
      onConfirm: () async {
        final result = await ref.read(deleteAccountProvider).call(account.id);
        if (result.isFailure) {
          throw result.failure;
        }
        ref.read(ledgerTickProvider.notifier).bump();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('支付方式'),
        actions: [
          IconButton(
            tooltip: '新增支付方式',
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _buildBody(accountsAsync),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: AppButton(
            label: '新增支付方式',
            filled: true,
            expand: true,
            icon: Icons.add_rounded,
            onPressed: _add,
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AsyncValue<List<Account>> accountsAsync) {
    if (accountsAsync.hasError && !accountsAsync.hasValue) {
      return AppError(
        message: '${accountsAsync.error}',
        onRetry: () => ref.invalidate(accountsProvider),
      );
    }
    if (!accountsAsync.hasValue) {
      return const SkeletonList();
    }
    final items = _visibleAccounts(accountsAsync.requireValue);
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorder: _reorder,
      proxyDecorator: (child, index, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final t = Curves.easeOut.transform(animation.value);
            return Material(
              color: Colors.transparent,
              elevation: 8 * t,
              shadowColor: const Color(0x33101828),
              borderRadius: BorderRadius.circular(20),
              child: child,
            );
          },
          child: child,
        );
      },
      itemBuilder: (context, index) {
        final item = items[index];
        return Padding(
          key: ValueKey(item.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: () => _openActions(item),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppTheme.primarySoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.account_balance_wallet_rounded, color: AppTheme.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.name,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    ReorderableDelayedDragStartListener(
                      index: index,
                      child: Semantics(
                        label: '长按拖动排序',
                        button: true,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: AppTheme.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<Account?> showAccountEditor({
  required BuildContext context,
  Account? account,
}) {
  return showAppBottomSheet<Account>(
    context: context,
    builder: (context) => AccountEditorSheet(account: account),
  );
}

class AccountEditorSheet extends ConsumerStatefulWidget {
  const AccountEditorSheet({super.key, this.account});

  final Account? account;

  @override
  ConsumerState<AccountEditorSheet> createState() => _AccountEditorSheetState();
}

class _AccountEditorSheetState extends ConsumerState<AccountEditorSheet> {
  late final TextEditingController _name;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.account?.name ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(saveAccountProvider).call(
          id: widget.account?.id,
          name: _name.text,
        );
    if (!mounted) return;
    if (result.isFailure) {
      setState(() {
        _saving = false;
        _error = result.failure.message;
      });
      return;
    }
    Navigator.pop(context, result.requireValue);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.account != null;
    return AppSheetScaffold(
      title: editing ? '重命名支付方式' : '新增支付方式',
      footer: SizedBox(
        width: double.infinity,
        child: AppButton(
          label: editing ? '保存' : '添加',
          filled: true,
          expand: true,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 12,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: '支付方式名称',
              hintText: '例如：信用卡、公积金',
              counterText: '',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppTheme.expense)),
          ],
        ],
      ),
    );
  }
}
