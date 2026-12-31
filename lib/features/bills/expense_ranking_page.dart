import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_widgets.dart' show EmptyState;
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../record/record_page.dart';
import 'widgets/ranking_row.dart';

/// 某个月的支出排行：这个月每一笔支出，金额从大到小。
/// 从月账单详情的「查看更多」进来。
class ExpenseRankingPage extends ConsumerWidget {
  const ExpenseRankingPage({super.key, required this.month});

  /// 要看的月份，只用到年月。
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = DateTime(month.year, month.month);
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final hideAmounts = ref.watch(privacyHiddenProvider);

    final Widget body;
    final failed =
        (transactions.hasError && !transactions.hasValue) ||
        (categories.hasError && !categories.hasValue);
    if (failed) {
      body = AppError(
        message:
            '${transactions.hasError ? transactions.error : categories.error}',
        onRetry: () {
          ref.invalidate(transactionsProvider);
          ref.invalidate(categoriesProvider);
        },
      );
    } else if (!transactions.hasValue || !categories.hasValue) {
      body = const ExpenseRankingPageSkeleton();
    } else {
      final ranking = ref.watch(monthlyReportProvider(target)).expenseRanking;
      final known = {
        for (final category in categories.requireValue) category.id: category,
      };
      body = RefreshScaffold(
        onRefresh: () async {
          ref.invalidate(transactionsProvider);
          ref.invalidate(categoriesProvider);
          try {
            await Future.wait([
              ref.read(transactionsProvider.future),
              ref.read(categoriesProvider.future),
            ]);
          } catch (_) {
            rethrow;
          }
        },
        child: ranking.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: const [
                  EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: '本月还没有支出',
                    message: '记下支出之后，这里会按金额从大到小列出来。',
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: ranking.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (_, index) {
                  final tx = ranking[index];
                  final category = known[tx.categoryId];
                  return Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: RankingRow(
                      id: 'ranking-row-$index',
                      rank: index + 1,
                      transaction: tx,
                      categoryName: category?.name ?? '未分类',
                      categoryIconKey: category?.iconKey ?? '',
                      hideAmounts: hideAmounts,
                      // 点一笔进去改这笔账，和首页一致。
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => RecordPage(transaction: tx),
                        ),
                      ),
                    ),
                  );
                },
              ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: Text('${target.year}年${target.month}月支出排行'),
        actions: const [
          PrivacyToggleButton(key: Key('ranking-privacy-toggle')),
        ],
      ),
      body: body,
    );
  }
}
