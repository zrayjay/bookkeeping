import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_overlay_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/account_choice_chip.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../app/widgets/app_widgets.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/services/transfer_account_policy.dart';

class InboxPage extends ConsumerWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts = ref.watch(draftsProvider);
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('待确认'),
        actions: const [PrivacyToggleButton(key: Key('inbox-privacy-toggle'))],
      ),
      body: _buildBody(context, ref, drafts),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<CaptureDraft>> drafts,
  ) {
    if (drafts.hasError && !drafts.hasValue) {
      return AppError(
        message: '${drafts.error}',
        onRetry: () => ref.invalidate(draftsProvider),
      );
    }
    if (!drafts.hasValue) {
      return const SkeletonList();
    }
    final items = drafts.requireValue;
    return RefreshScaffold(
      onRefresh: () async {
        ref.invalidate(draftsProvider);
        try {
          await ref.read(draftsProvider.future);
        } catch (_) {
          rethrow;
        }
      },
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 48),
                EmptyState(
                  icon: Icons.inbox_outlined,
                  title: '没有待确认记录',
                  message: '识别成功会直接入账；金额或商户不确定时，会出现在这里。',
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              itemCount: items.length + (items.length > 1 ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (items.length > 1 && index == 0) {
                  return _InboxBatchBar(drafts: items);
                }
                final draft = items[items.length > 1 ? index - 1 : index];
                return _DraftCard(draft: draft);
              },
            ),
    );
  }
}

class _InboxBatchBar extends ConsumerStatefulWidget {
  const _InboxBatchBar({required this.drafts});

  final List<CaptureDraft> drafts;

  @override
  ConsumerState<_InboxBatchBar> createState() => _InboxBatchBarState();
}

class _InboxBatchBarState extends ConsumerState<_InboxBatchBar> {
  bool _busy = false;

  Future<void> _confirmAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    var confirmed = 0;
    var failed = 0;
    String? lastError;
    try {
      for (final draft in widget.drafts) {
        final result = await ref.read(confirmDraftProvider).call(draft);
        if (result.isFailure) {
          failed += 1;
          lastError = result.failure.message;
        } else {
          confirmed += 1;
        }
      }
      ref.read(ledgerTickProvider.notifier).bump();
      if (!mounted) return;
      if (failed == 0) {
        showAppToast(context, '已确认 $confirmed 笔', tone: AppToastTone.success);
      } else if (confirmed == 0) {
        showAppToast(context, lastError ?? '确认失败', tone: AppToastTone.error);
      } else {
        showAppToast(
          context,
          '已确认 $confirmed 笔，$failed 笔未完成',
          tone: AppToastTone.info,
        );
      }
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '$error', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discardAll() async {
    if (_busy) return;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '全部丢弃',
      message: '会丢掉这 ${widget.drafts.length} 条待确认记录，不会写入账本。',
      confirmLabel: '丢弃',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      for (final draft in widget.drafts) {
        await ref.read(discardDraftProvider).call(draft.id);
      }
      ref.read(ledgerTickProvider.notifier).bump();
      if (!mounted) return;
      showAppToast(
        context,
        '已丢弃 ${widget.drafts.length} 条',
        tone: AppToastTone.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '$error', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AppOverlayButton(
            label: '全部丢弃',
            compact: true,
            loading: _busy,
            backgroundColor: AppOverlayColors.of(context).dangerSoft,
            foregroundColor: AppOverlayColors.of(context).danger,
            onPressed: _busy ? null : _discardAll,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AppOverlayButton(
            label: '全部确认',
            compact: true,
            filled: true,
            loading: _busy,
            onPressed: _busy ? null : _confirmAll,
          ),
        ),
      ],
    );
  }
}

class _DraftCard extends ConsumerStatefulWidget {
  const _DraftCard({required this.draft});

  final CaptureDraft draft;

  @override
  ConsumerState<_DraftCard> createState() => _DraftCardState();
}

class _DraftCardState extends ConsumerState<_DraftCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      ref.read(ledgerTickProvider.notifier).bump();
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '$error', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final updated = await showAppBottomSheet<CaptureDraft>(
      context: context,
      builder: (context) => _DraftEditor(draft: widget.draft),
    );
    if (updated == null) return;
    final result = await ref.read(updateDraftProvider).call(updated);
    if (result.isFailure) {
      throw result.failure;
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat('M月d日 HH:mm').format(draft.occurredAt),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            draft.merchant,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            privacyYuan(
              draft.amount,
              hidden: ref.watch(privacyHiddenProvider),
              withSymbol: true,
            ),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${draft.type.label} · ${draft.reason}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppOverlayButton(
                  label: '丢弃',
                  compact: true,
                  loading: _busy,
                  backgroundColor: AppOverlayColors.of(context).dangerSoft,
                  foregroundColor: AppOverlayColors.of(context).danger,
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => ref.read(discardDraftProvider).call(draft.id),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppOverlayButton(
                  label: '修改',
                  compact: true,
                  loading: _busy,
                  backgroundColor: AppOverlayColors.of(context).primarySoft,
                  foregroundColor: AppOverlayColors.of(context).primary,
                  onPressed: _busy ? null : () => _run(_edit),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppOverlayButton(
                  label: '确认入账',
                  compact: true,
                  filled: true,
                  loading: _busy,
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          final result = await ref
                              .read(confirmDraftProvider)
                              .call(draft);
                          if (result.isFailure) {
                            throw result.failure;
                          }
                        }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DraftEditor extends ConsumerStatefulWidget {
  const _DraftEditor({required this.draft});

  final CaptureDraft draft;

  @override
  ConsumerState<_DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends ConsumerState<_DraftEditor> {
  late final TextEditingController _amount;
  late final TextEditingController _merchant;
  late String _accountId;
  late String? _counterAccountId;
  late String _categoryId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: widget.draft.amount.formatYuan(withSymbol: false),
    );
    _merchant = TextEditingController(
      text: widget.draft.merchant == '未填写商户' ? '' : widget.draft.merchant,
    );
    _accountId = widget.draft.accountId;
    _counterAccountId = widget.draft.counterAccountId;
    _categoryId = widget.draft.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    super.dispose();
  }

  void _save() {
    final parsed = Money.parseYuan(_amount.text);
    if (parsed.isFailure) {
      setState(() => _error = parsed.failure.message);
      return;
    }
    if (parsed.requireValue.fen <= 0) {
      setState(() => _error = '金额必须大于 0');
      return;
    }
    Navigator.pop(
      context,
      widget.draft.copyWith(
        amount: parsed.requireValue,
        merchant: _merchant.text.trim().isEmpty
            ? '未填写商户'
            : _merchant.text.trim(),
        accountId: _accountId,
        counterAccountId: widget.draft.type == TransactionType.transfer
            ? _counterAccountId
            : null,
        categoryId: _categoryId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? [];
    final categories = (ref.watch(categoriesProvider).value ?? [])
        .where(
          (item) => widget.draft.type == TransactionType.income
              ? item.type == TransactionType.income
              : item.type == TransactionType.expense,
        )
        .toList();
    return AppSheetScaffold(
      title: '修改待确认',
      trailing: AppSheetTextButton(
        label: '保存',
        emphasized: true,
        onPressed: _save,
      ),
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: '金额',
              prefixText: '¥  ',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _merchant,
            decoration: const InputDecoration(labelText: '商户或来源'),
          ),
          const SizedBox(height: 16),
          const Text('支付方式', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final account in accounts)
                ChoiceChip(
                  avatar: accountIconGlyph(account, size: 18),
                  label: Text(account.name),
                  selected: _accountId == account.id,
                  onSelected: (_) => setState(() {
                    _accountId = account.id;
                    // 换了转出账户后，原来的转入不能还是它自己。
                    if (_counterAccountId == account.id) {
                      _counterAccountId = null;
                    }
                  }),
                ),
            ],
          ),
          if (widget.draft.type == TransactionType.transfer) ...[
            const SizedBox(height: 16),
            const Text('转入方式', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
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
          const SizedBox(height: 16),
          const Text('分类', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in categories)
                ChoiceChip(
                  label: Text(category.name),
                  selected: _categoryId == category.id,
                  onSelected: (_) => setState(() => _categoryId = category.id),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppTheme.expense)),
          ],
        ],
      ),
    );
  }
}
