import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';

class LedgerSelectionBar extends StatelessWidget {
  const LedgerSelectionBar({
    super.key,
    required this.selectedCount,
    required this.busy,
    required this.onDelete,
    required this.onRecategorize,
    this.onReaccount,
    this.safeArea = true,
  });

  final int selectedCount;
  final bool busy;
  final VoidCallback? onDelete;
  final VoidCallback? onRecategorize;
  final VoidCallback? onReaccount;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final enabled = selectedCount > 0 && !busy;
    final compact = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(
        children: [
          Text(
            '已选 $selectedCount 笔',
            style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: enabled ? onRecategorize : null,
                  style: compact,
                  child: const Text('改分类'),
                ),
                if (onReaccount != null)
                  TextButton(
                    onPressed: enabled ? onReaccount : null,
                    style: compact,
                    child: const Text('改支付方式'),
                  ),
                TextButton(
                  onPressed: enabled ? onDelete : null,
                  style: compact.copyWith(
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        return AppTheme.expense.withValues(alpha: 0.38);
                      }
                      return AppTheme.expense;
                    }),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('删除'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Material(
      color: AppTheme.surface,
      child: safeArea ? SafeArea(top: false, child: body) : body,
    );
  }
}
