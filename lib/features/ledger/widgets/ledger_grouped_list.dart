import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../app/widgets/app_widgets.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';

class LedgerGroupedList extends StatelessWidget {
  const LedgerGroupedList({
    super.key,
    required this.items,
    required this.categories,
    required this.selecting,
    required this.selectedIds,
    required this.onToggle,
    required this.onOpen,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 24),
  });

  final List<LedgerTransaction> items;
  final List<Category> categories;
  final bool selecting;
  final Set<String> selectedIds;
  final ValueChanged<LedgerTransaction> onToggle;
  final ValueChanged<LedgerTransaction> onOpen;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final categoryNames = {for (final category in categories) category.id: category.name};
    final categoryIcons = {for (final category in categories) category.id: category.iconKey};
    final groups = <DateTime, List<LedgerTransaction>>{};
    for (final tx in items) {
      final day = DateTime(tx.occurredAt.year, tx.occurredAt.month, tx.occurredAt.day);
      groups.putIfAbsent(day, () => []).add(tx);
    }

    return ListView.builder(
      padding: padding,
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final day = groups.keys.elementAt(index);
        final dayItems = groups[day]!;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${DateFormat('yyyy-MM-dd').format(day)}  ${dayHeaderLabel(day).split('  ').last}',
                style: AppType.bodyStyle(weight: FontWeight.w700),
              ),
              for (final tx in dayItems)
                LedgerRow(
                  key: ValueKey(tx.id),
                  transaction: tx,
                  categoryName: categoryNames[tx.categoryId] ?? '未分类',
                  categoryIconKey: categoryIcons[tx.categoryId] ?? '',
                  selecting: selecting,
                  selected: selectedIds.contains(tx.id),
                  onTap: () => selecting ? onToggle(tx) : onOpen(tx),
                ),
            ],
          ),
        );
      },
    );
  }
}
