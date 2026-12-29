import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/category_budget.dart';
import '../../domain/ledger/entities/ledger_enums.dart';

class CategoryBudgetsPage extends ConsumerWidget {
  const CategoryBudgetsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories =
        (ref.watch(categoriesProvider).asData?.value ?? const <Category>[])
            .where((item) => item.type == TransactionType.expense)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final budgets =
        ref.watch(categoryBudgetsProvider).asData?.value ??
        const <String, int>{};
    final progress = {
      for (final item
          in ref.watch(categoryBudgetProgressProvider).asData?.value ??
              const <CategoryBudgetProgress>[])
        item.categoryId: item,
    };

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('分类预算'),
        actions: const [
          PrivacyToggleButton(key: Key('category-budget-privacy-toggle')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          const Text(
            '给常用支出分类设每月上限。超支会在资产页标出来。',
            style: TextStyle(color: AppTheme.secondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          for (final category in categories) ...[
            _BudgetRow(
              category: category,
              budgetFen: budgets[category.id] ?? 0,
              spentFen: progress[category.id]?.spentFen ?? 0,
              hideAmounts: ref.watch(privacyHiddenProvider),
              onTap: () =>
                  _edit(context, ref, category, budgets[category.id] ?? 0),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    Category category,
    int currentFen,
  ) async {
    final controller = TextEditingController(
      text: currentFen <= 0
          ? ''
          : Money.fromFen(currentFen).formatYuan(withSymbol: false),
    );
    final saved = await showAppBottomSheet<bool>(
      context: context,
      builder: (context) {
        return AppSheetScaffold(
          title: '${category.name}预算',
          footer: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('保存'),
            ),
          ),
          child: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: '每月预算，留空表示不限制'),
          ),
        );
      },
    );
    if (saved != true) return;
    final result = await ref
        .read(saveCategoryBudgetProvider)
        .call(categoryId: category.id, amountYuan: controller.text);
    if (!context.mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({
    required this.category,
    required this.budgetFen,
    required this.spentFen,
    required this.hideAmounts,
    required this.onTap,
  });

  final Category category;
  final int budgetFen;
  final int spentFen;
  final bool hideAmounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final overspent = budgetFen > 0 && spentFen > budgetFen;
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      category.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    budgetFen <= 0
                        ? '未设置'
                        : '${privacyFen(spentFen, hidden: hideAmounts)} / ${privacyFen(budgetFen, hidden: hideAmounts)}',
                    style: TextStyle(
                      color: overspent ? AppTheme.expense : AppTheme.secondary,
                    ),
                  ),
                ],
              ),
              if (budgetFen > 0) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (spentFen / budgetFen).clamp(0.0, 1.0),
                    minHeight: 8,
                    color: overspent ? AppTheme.expense : AppTheme.primary,
                    backgroundColor: AppTheme.chip,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
