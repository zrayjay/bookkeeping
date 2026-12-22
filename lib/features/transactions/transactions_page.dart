import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../domain/ledger/entities/ledger_enums.dart';

class TransactionsPage extends ConsumerWidget {
  const TransactionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final accounts = ref.watch(accountsProvider);
    final formatter = DateFormat('MM-dd HH:mm');

    return transactions.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('流水加载失败：$error')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(child: Text('还没有流水'));
        }
        final categoryNames = {
          for (final category in categories.asData?.value ?? []) category.id: category.name,
        };
        final accountNames = {
          for (final account in accounts.asData?.value ?? []) account.id: account.name,
        };
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final tx = items[index];
            final income = tx.type == TransactionType.income;
            return ListTile(
              title: Text(tx.merchant),
              subtitle: Text(
                '${formatter.format(tx.occurredAt)} · ${accountNames[tx.accountId] ?? ''} · ${categoryNames[tx.categoryId] ?? ''}',
              ),
              trailing: Text(
                '${income ? '+' : '-'}${tx.amount.formatYuan()}',
                style: TextStyle(
                  color: income ? AppTheme.pine : AppTheme.clay,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onLongPress: () async {
                await ref.read(deleteTransactionProvider).call(tx.id);
                ref.read(ledgerTickProvider.notifier).bump();
              },
            );
          },
        );
      },
    );
  }
}
