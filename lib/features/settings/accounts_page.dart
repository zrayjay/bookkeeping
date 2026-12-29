import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/skeleton_loading.dart';
import '../../domain/ledger/account_icon_keys.dart';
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

  Future<void> _edit(Account account) async {
    final updated = await showAccountEditor(context: context, account: account);
    if (updated != null && mounted) {
      ref.read(ledgerTickProvider.notifier).bump();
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
        return _AccountManageTile(
          key: ValueKey(item.id),
          account: item,
          index: index,
          onEdit: () => _edit(item),
          onDelete: () => _delete(item),
        );
      },
    );
  }
}

class _AccountManageTile extends StatefulWidget {
  const _AccountManageTile({
    super.key,
    required this.account,
    required this.index,
    required this.onEdit,
    required this.onDelete,
  });

  final Account account;
  final int index;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_AccountManageTile> createState() => _AccountManageTileState();
}

class _AccountManageTileState extends State<_AccountManageTile> {
  static const _actionWidth = 88.0;
  double _offset = 0;

  bool get _open => _offset <= -_actionWidth + 0.5;

  void _close() {
    if (_offset == 0) return;
    setState(() => _offset = 0);
  }

  void _handleEdit() {
    if (_open) {
      _close();
      return;
    }
    widget.onEdit();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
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
                          widget.onDelete();
                        },
                        child: const Center(
                          child: Text(
                            '删除',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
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
                final shouldOpen = _offset < -_actionWidth / 2 || (details.primaryVelocity ?? 0) < -240;
                setState(() => _offset = shouldOpen ? -_actionWidth : 0);
              },
              child: Transform.translate(
                offset: Offset(_offset, 0),
                child: Material(
                  color: AppTheme.surface,
                  child: InkWell(
                    onTap: _handleEdit,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '删除支付方式',
                            onPressed: widget.onDelete,
                            visualDensity: VisualDensity.compact,
                            icon: Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: AppTheme.expense,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.remove, color: Colors.white, size: 16),
                            ),
                          ),
                          AccountIconBadge(account: widget.account),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              widget.account.name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                          ),
                          ReorderableDelayedDragStartListener(
                            index: widget.index,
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
              ),
            ),
          ],
        ),
      ),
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
  late String _iconKey;
  bool _iconTouched = false;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.account?.name ?? '');
    final current = widget.account;
    _iconKey = current == null
        ? 'wallet'
        : resolvedAccountIconKey(
            iconKey: current.iconKey,
            accountId: current.id,
            name: current.name,
          );
    _name.addListener(_syncIconFromName);
  }

  void _syncIconFromName() {
    if (widget.account != null || _iconTouched) return;
    final inferred = inferAccountIconKey(_name.text);
    if (inferred == null || inferred == _iconKey) return;
    setState(() => _iconKey = inferred);
  }

  @override
  void dispose() {
    _name.removeListener(_syncIconFromName);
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
          iconKey: _iconKey,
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
      title: editing ? '编辑支付方式' : '新增支付方式',
      scrollable: true,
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
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppTheme.primary,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: accountIconGlyphForKey(_iconKey, size: 34, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 8),
          for (final group in accountIconGroupsForPicker()) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 12, top: 14),
              child: Center(
                child: Text(
                  group.title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.muted),
                ),
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: group.icons.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
              ),
              itemBuilder: (context, index) {
                final option = group.icons[index];
                final active = option.key == _iconKey;
                return Tooltip(
                  message: option.label,
                  child: InkWell(
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setState(() {
                        _iconTouched = true;
                        _iconKey = option.key;
                      });
                    },
                    customBorder: const CircleBorder(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: active ? AppTheme.primary : AppTheme.chip,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: accountIconGlyphForKey(
                          option.key,
                          size: 24,
                          color: active ? Colors.white : AppTheme.secondary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
