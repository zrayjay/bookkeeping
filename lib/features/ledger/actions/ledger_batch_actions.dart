import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../app/widgets/app_overlays.dart';
import '../../../app/widgets/app_toast.dart';
import '../../../core/money/privacy_money.dart';
import '../../../application/ledger/reaccount_transactions.dart';
import '../../../application/ledger/recategorize_transactions.dart';
import '../../../domain/ledger/entities/account.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';
import '../../../domain/ledger/entities/transaction_query.dart';
import '../../../domain/ledger/services/category_assignment_policy.dart';
import '../../../domain/ledger/services/ledger_batch_summary.dart';
import '../../../domain/ledger/services/payment_method_assignment_policy.dart';
import '../widgets/account_pick_sheet.dart';
import '../widgets/category_pick_sheet.dart';

abstract class LedgerBatchAction {
  Future<bool> run({
    required BuildContext context,
    required WidgetRef ref,
    required List<LedgerTransaction> items,
  });
}

class DeleteLedgerBatchAction implements LedgerBatchAction {
  const DeleteLedgerBatchAction({LedgerBatchSummarizer? summarizer})
    : _summarizer = summarizer ?? const LedgerBatchSummarizer();

  final LedgerBatchSummarizer _summarizer;

  @override
  Future<bool> run({
    required BuildContext context,
    required WidgetRef ref,
    required List<LedgerTransaction> items,
  }) async {
    if (items.isEmpty) return false;
    final summary = _summarizer.summarize(items);
    final hideAmounts = ref.read(privacyHiddenProvider);
    final transferHint = summary.transferCount > 0
        ? '其中转账 ${summary.transferCount} 笔，会同时影响两个支付方式余额。'
        : '';
    var deleted = false;
    await showAppConfirmDialog(
      context: context,
      title: '删除这 ${summary.count} 笔账？',
      message:
          '支出 ${privacyYuan(summary.expense, hidden: hideAmounts, withSymbol: true)}，收入 ${privacyYuan(summary.income, hidden: hideAmounts, withSymbol: true)}。$transferHint删除后 5 秒内可以撤销。',
      confirmLabel: '删除',
      destructive: true,
      onConfirm: () async {
        final result = await ref.read(deleteTransactionsProvider).call([
          for (final item in items) item.id,
        ]);
        if (result.isFailure) {
          throw result.failure;
        }
        deleted = true;
        ref.read(ledgerTickProvider.notifier).bump();
        if (!context.mounted) return;
        final snapshots = result.requireValue.deleted;
        showAppToast(
          context,
          '已删除 ${snapshots.length} 笔',
          tone: AppToastTone.success,
          actionLabel: '撤销',
          duration: const Duration(seconds: 5),
          onAction: () async {
            final restored = await ref
                .read(restoreTransactionsProvider)
                .call(snapshots);
            if (!context.mounted) return;
            if (restored.isFailure) {
              showAppToast(
                context,
                restored.failure.message,
                tone: AppToastTone.error,
              );
              return;
            }
            ref.read(ledgerTickProvider.notifier).bump();
            showAppToast(
              context,
              '已恢复 ${restored.requireValue} 笔',
              tone: AppToastTone.success,
            );
          },
        );
      },
    );
    return deleted;
  }
}

class RecategorizeLedgerBatchAction implements LedgerBatchAction {
  RecategorizeLedgerBatchAction({
    required this.categories,
    CategoryAssignmentPolicy? policy,
  }) : _policy = policy ?? const CategoryAssignmentPolicy();

  final List<Category> categories;
  final CategoryAssignmentPolicy _policy;

  @override
  Future<bool> run({
    required BuildContext context,
    required WidgetRef ref,
    required List<LedgerTransaction> items,
  }) async {
    if (items.isEmpty) return false;
    var targetItems = items;
    var expected = _policy.expectedType(targetItems);
    if (expected == null) {
      final choice = await showAppActionSheet<String>(
        context: context,
        title: '收入和支出要分开改',
        items: const [
          AppActionSheetItem(value: 'income', label: '只选收入'),
          AppActionSheetItem(value: 'expense', label: '只选支出'),
        ],
      );
      if (choice == null || !context.mounted) return false;
      targetItems = [
        for (final item in items)
          if (choice == 'income'
              ? isIncomeSide(item.type)
              : !isIncomeSide(item.type))
            item,
      ];
      expected = _policy.expectedType(targetItems);
      if (targetItems.isEmpty || expected == null) return false;
    }

    final options = categories.where((item) => item.type == expected).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    if (options.isEmpty) {
      showAppToast(context, '没有可用分类', tone: AppToastTone.error);
      return false;
    }

    final picked = await showAppBottomSheet<CategoryPickResult>(
      context: context,
      builder: (context) => CategoryPickSheet(categories: options),
    );
    if (picked == null || !context.mounted) return false;

    var changed = false;
    await showAppConfirmDialog(
      context: context,
      title: '改分类',
      message: '将 ${targetItems.length} 笔改到 ${picked.category.name}',
      confirmLabel: '确认',
      onConfirm: () async {
        final result = await ref
            .read(recategorizeTransactionsProvider)
            .call(
              RecategorizeTransactionsCommand(
                ids: [for (final item in targetItems) item.id],
                categoryId: picked.category.id,
                rememberMerchants: picked.rememberMerchants,
              ),
            );
        if (result.isFailure) {
          throw result.failure;
        }
        changed = true;
        ref.read(ledgerTickProvider.notifier).bump();
        if (!context.mounted) return;
        final value = result.requireValue;
        final skipped = value.skipped > 0 ? '，跳过 ${value.skipped} 笔' : '';
        showAppToast(
          context,
          '已改 ${value.updated} 笔$skipped',
          tone: AppToastTone.success,
        );
      },
    );
    return changed;
  }
}

class ReaccountLedgerBatchAction implements LedgerBatchAction {
  ReaccountLedgerBatchAction({
    required this.accounts,
    PaymentMethodAssignmentPolicy? policy,
  }) : _policy = policy ?? const PaymentMethodAssignmentPolicy();

  final List<Account> accounts;
  final PaymentMethodAssignmentPolicy _policy;

  @override
  Future<bool> run({
    required BuildContext context,
    required WidgetRef ref,
    required List<LedgerTransaction> items,
  }) async {
    if (items.isEmpty) return false;
    final transferCount = _policy.transferCount(items);
    if (_policy.changeable(items).isEmpty) {
      showAppToast(context, '选中的都是转账，请单笔修改');
      return false;
    }

    final picked = await showAppBottomSheet<Account>(
      context: context,
      builder: (context) => AccountPickSheet(accounts: accounts),
    );
    if (picked == null || !context.mounted) return false;

    final transferHint = transferCount > 0
        ? '转账 $transferCount 笔不会修改，请单笔编辑。'
        : '';
    var changed = false;
    await showAppConfirmDialog(
      context: context,
      title: '改支付方式',
      message:
          '将 ${_policy.changeable(items).length} 笔改到 ${picked.name}。$transferHint',
      confirmLabel: '确认',
      onConfirm: () async {
        final result = await ref
            .read(reaccountTransactionsProvider)
            .call(
              ReaccountTransactionsCommand(
                ids: [for (final item in items) item.id],
                accountId: picked.id,
              ),
            );
        if (result.isFailure) {
          throw result.failure;
        }
        changed = true;
        ref.read(ledgerTickProvider.notifier).bump();
        if (!context.mounted) return;
        final value = result.requireValue;
        final skipped = value.skippedTransfers > 0
            ? '，跳过转账 ${value.skippedTransfers} 笔'
            : '';
        showAppToast(
          context,
          '已改 ${value.updated} 笔$skipped',
          tone: AppToastTone.success,
        );
      },
    );
    return changed;
  }
}

class LedgerBatchCoordinator {
  const LedgerBatchCoordinator();

  Future<bool> execute({
    required LedgerBatchAction action,
    required BuildContext context,
    required WidgetRef ref,
    required List<LedgerTransaction> items,
  }) {
    return action.run(context: context, ref: ref, items: items);
  }
}
