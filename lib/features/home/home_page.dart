import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(summaryProvider);
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);

    return summary.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('总账加载失败：$error')),
      data: (data) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
          children: [
            Text('本月结余', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              data.monthBalance.formatYuan(),
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: _StatTile(label: '本月支出', value: data.monthExpense.formatYuan(), color: AppTheme.clay)),
                const SizedBox(width: 12),
                Expanded(child: _StatTile(label: '本月收入', value: data.monthIncome.formatYuan(), color: AppTheme.pine)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _StatTile(label: '今日支出', value: data.todayExpense.formatYuan(), color: AppTheme.clay)),
                const SizedBox(width: 12),
                Expanded(child: _StatTile(label: '今日收入', value: data.todayIncome.formatYuan(), color: AppTheme.pine)),
              ],
            ),
            const SizedBox(height: 28),
            Text('本月分类', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (data.monthCategorySpend.isEmpty)
              const Text('这个月还没有支出记录')
            else
              ...data.monthCategorySpend.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(item.categoryName)),
                      Text(item.amount.formatYuan(), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 28),
            Text('最近流水', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            transactions.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Text('流水加载失败：$error'),
              data: (items) {
                if (items.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('还没有账。可以手动记一笔，或从相册识别支付截图。'),
                  );
                }
                final categoryNames = {
                  for (final category in categories.asData?.value ?? <Category>[]) category.id: category.name,
                };
                return Column(
                  children: items.take(8).map((tx) {
                    final isIncome = tx.type == TransactionType.income;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tx.merchant),
                      subtitle: Text('${categoryNames[tx.categoryId] ?? '未分类'} · ${tx.type.label}'),
                      trailing: Text(
                        '${isIncome ? '+' : '-'}${tx.amount.formatYuan()}',
                        style: TextStyle(
                          color: isIncome ? AppTheme.pine : AppTheme.clay,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }
}
