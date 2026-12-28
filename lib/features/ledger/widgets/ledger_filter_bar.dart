import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/glass_segmented_tabs.dart';
import '../../../domain/ledger/entities/account.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/entities/transaction_query.dart';

class LedgerFilterBar extends StatelessWidget {
  const LedgerFilterBar({
    super.key,
    required this.keywordController,
    required this.query,
    required this.categories,
    required this.accounts,
    required this.resultLabel,
    required this.onKeywordChanged,
    required this.onTimeScopeSelected,
    required this.onPickType,
    required this.onPickCategory,
    required this.onPickAccount,
    required this.onPickSource,
    required this.onPickAmount,
    required this.onClear,
  });

  final TextEditingController keywordController;
  final TransactionQuery query;
  final List<Category> categories;
  final List<Account> accounts;
  final String resultLabel;
  final ValueChanged<String> onKeywordChanged;
  final ValueChanged<int> onTimeScopeSelected;
  final VoidCallback onPickType;
  final VoidCallback onPickCategory;
  final VoidCallback onPickAccount;
  final VoidCallback onPickSource;
  final VoidCallback onPickAmount;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: [
          TextField(
            controller: keywordController,
            decoration: const InputDecoration(
              hintText: '搜索商户、备注、分类或金额',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: onKeywordChanged,
          ),
          const SizedBox(height: 10),
          GlassSegmentedTabs(
            labels: const ['当前月', '全部', '自定义'],
            selectedIndex: switch (query.timeScope) {
              TransactionTimeScope.month => 0,
              TransactionTimeScope.all => 1,
              TransactionTimeScope.custom => 2,
            },
            onSelect: onTimeScopeSelected,
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipButton(
                  label: query.type?.label ?? '类型',
                  selected: query.type != null,
                  onTap: onPickType,
                ),
                _FilterChipButton(
                  label: _categoryLabel(),
                  selected: query.categoryId != null,
                  onTap: onPickCategory,
                ),
                _FilterChipButton(
                  label: _accountLabel(),
                  selected: query.accountId != null,
                  onTap: onPickAccount,
                ),
                if (query.importBatchId != null && query.importBatchId!.isNotEmpty)
                  _FilterChipButton(
                    label: '本次导入',
                    selected: true,
                    onTap: onClear,
                  ),
                _FilterChipButton(
                  label: query.source?.label ?? '来源',
                  selected: query.source != null,
                  onTap: onPickSource,
                ),
                _FilterChipButton(
                  label: '金额',
                  selected: query.minFen != null || query.maxFen != null,
                  onTap: onPickAmount,
                ),
                if (query.hasFilter || keywordController.text.trim().isNotEmpty)
                  TextButton(onPressed: onClear, child: const Text('清除筛选')),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              resultLabel,
              style: const TextStyle(color: AppTheme.secondary, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  String _categoryLabel() {
    final id = query.categoryId;
    if (id == null) return '分类';
    for (final category in categories) {
      if (category.id == id) return category.name;
    }
    return '分类';
  }

  String _accountLabel() {
    final id = query.accountId;
    if (id == null) return '支付方式';
    for (final account in accounts) {
      if (account.id == id) return account.name;
    }
    return '支付方式';
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        label: Text(label),
        onPressed: onTap,
        backgroundColor: selected ? AppTheme.primarySoft : AppTheme.surface,
        side: BorderSide(color: selected ? AppTheme.primary : AppTheme.line),
      ),
    );
  }
}
