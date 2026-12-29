import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/money/privacy_money.dart';
import '../../../domain/chat/entities/chat_turn.dart';

class ChatResultSurface extends StatelessWidget {
  const ChatResultSurface({super.key, required this.child, this.tint});

  final Widget child;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint ?? AppTheme.canvas,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: child,
      ),
    );
  }
}

class ChatQueryCard extends ConsumerWidget {
  const ChatQueryCard({super.key, required this.result});

  final ChatQueryResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '收入 ${privacyYuan(result.income, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.income),
          ),
          Text(
            '支出 ${privacyYuan(result.expense, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.expense),
          ),
          Text(
            '结余 ${privacyYuan(result.balance, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.ink),
          ),
          if (result.categories.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final item in result.categories.take(5))
              Text(
                '${item.categoryName}  ${privacyYuan(item.amount, hidden: hideAmounts, withSymbol: true)}',
                style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
              ),
          ],
          if (result.transactions.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final tx in result.transactions.take(4))
              Text(
                '${tx.merchant}  ${privacyYuan(tx.amount, hidden: hideAmounts, withSymbol: true)}',
                style: const TextStyle(color: AppTheme.muted, fontSize: 11),
              ),
          ],
        ],
      ),
    );
  }
}

class ChatAssetCard extends ConsumerWidget {
  const ChatAssetCard({super.key, required this.result});

  final ChatAssetResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '总资产 ${privacyYuan(result.total, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in result.items)
            Text(
              '${item.account.name}  ${privacyYuan(item.balance, hidden: hideAmounts, withSymbol: true)}',
              style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class ChatBudgetCard extends ConsumerWidget {
  const ChatBudgetCard({super.key, required this.result});

  final ChatBudgetResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '本月预算',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '预算 ${privacyYuan(result.budget, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.ink),
          ),
          Text(
            '已花 ${privacyYuan(result.spent, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.expense),
          ),
          Text(
            '剩余 ${privacyYuan(result.remaining, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.income),
          ),
        ],
      ),
    );
  }
}

class ChatCompareCard extends ConsumerWidget {
  const ChatCompareCard({super.key, required this.result});

  final ChatCompareResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '收支对比',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${result.currentTitle} 支出 ${privacyYuan(result.currentExpense, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.expense),
          ),
          Text(
            '${result.previousTitle} 支出 ${privacyYuan(result.previousExpense, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
          ),
          Text(
            '支出差额 ${privacyYuan(result.expenseDelta, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.ink),
          ),
          const SizedBox(height: 6),
          Text(
            '${result.currentTitle} 收入 ${privacyYuan(result.currentIncome, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.income),
          ),
          Text(
            '${result.previousTitle} 收入 ${privacyYuan(result.previousIncome, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
          ),
          Text(
            '收入差额 ${privacyYuan(result.incomeDelta, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.ink),
          ),
        ],
      ),
    );
  }
}

class ChatAnalysisCard extends ConsumerWidget {
  const ChatAnalysisCard({super.key, required this.result});

  final ChatAnalysisResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          if (result.trend.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final point in result.trend)
              Text(
                '${point.label}  收入 ${privacyYuan(point.income, hidden: hideAmounts, withSymbol: true)}  支出 ${privacyYuan(point.expense, hidden: hideAmounts, withSymbol: true)}',
                style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
              ),
          ],
          if (result.shares.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '合计 ${privacyYuan(result.total, hidden: hideAmounts, withSymbol: true)}',
              style: const TextStyle(fontSize: 14, color: AppTheme.ink),
            ),
            const SizedBox(height: 6),
            for (final item in result.shares.take(8))
              Text(
                '${item.categoryName}  ${privacyYuan(item.amount, hidden: hideAmounts, withSymbol: true)}  ${item.percent}',
                style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}

class ChatAnnualBillCard extends ConsumerWidget {
  const ChatAnnualBillCard({super.key, required this.result});

  final ChatAnnualBillResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${result.year}年账单',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '收入 ${privacyYuan(result.income, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.income),
          ),
          Text(
            '支出 ${privacyYuan(result.expense, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.expense),
          ),
          Text(
            '结余 ${privacyYuan(result.balance, hidden: hideAmounts, withSymbol: true)}',
            style: const TextStyle(fontSize: 14, color: AppTheme.ink),
          ),
          if (result.months.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final item in result.months)
              Text(
                '${item.month}月  收入 ${privacyYuan(item.income, hidden: hideAmounts, withSymbol: true)}  支出 ${privacyYuan(item.expense, hidden: hideAmounts, withSymbol: true)}  结余 ${privacyYuan(item.balance, hidden: hideAmounts, withSymbol: true)}',
                style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}

class ChatPendingCard extends ConsumerWidget {
  const ChatPendingCard({
    super.key,
    required this.action,
    this.onConfirm,
    this.onCancel,
  });

  final ChatPendingAction action;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return ChatResultSurface(
      tint: AppTheme.primarySoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            action.title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            privacyText(action.detail, hidden: hideAmounts),
            style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: onCancel,
                child: const Text('取消', maxLines: 1, softWrap: false),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onConfirm,
                child: const Text('确认', maxLines: 1, softWrap: false),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ChatRecordCard extends StatelessWidget {
  const ChatRecordCard({super.key, required this.transactionLabel});

  final String transactionLabel;

  @override
  Widget build(BuildContext context) {
    return ChatResultSurface(
      tint: AppTheme.primarySoft,
      child: Text(
        transactionLabel,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppTheme.ink,
        ),
      ),
    );
  }
}
