import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_type.dart';
import '../../../app/theme/category_visuals.dart';
import '../../../core/money/privacy_money.dart';
import '../../../core/time/local_time.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';

/// 详情页的「支出排行」只列前几名，其余的进排行页看。
const rankingPreviewCount = 3;

/// 支出排行里的一行：名次、这笔账、分类和几号、金额。
class RankingRow extends StatelessWidget {
  const RankingRow({
    super.key,
    required this.id,
    required this.rank,
    required this.transaction,
    required this.categoryName,
    this.categoryIconKey = '',
    required this.hideAmounts,
    this.showDay = true,
    this.onTap,
  });

  /// 这一行和它里面几个文字的 key 前缀。
  final String id;

  /// 第几名，从 1 开始。
  final int rank;
  final LedgerTransaction transaction;
  final String categoryName;

  /// 分类自己选的图标；分类已经删掉时是空字符串。
  final String categoryIconKey;

  /// 第二行要不要带「几日」。列表里都是同一天的账时不用带。
  final bool showDay;

  /// 隐私模式：金额打码。
  final bool hideAmounts;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final visual = categoryVisual(tx.categoryId, iconKey: categoryIconKey);
    // 商户和备注都空着时写分类名，和首页的账单行一样。
    final title = tx.merchant.trim().isNotEmpty
        ? tx.merchant
        : (tx.note.trim().isNotEmpty ? tx.note : categoryName);
    final day = asLocalTime(tx.occurredAt).day;
    final note = showDay ? '$categoryName · $day日' : categoryName;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key(id),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.chip,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$rank',
                  key: Key('$id-rank'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: visual.tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(visual.icon, size: 18, color: visual.tint),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      key: Key('$id-merchant'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyStyle(weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      note,
                      key: Key('$id-note'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.captionStyle(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                // 支出前面加负号，和首页的账单行一致。
                '−${privacyYuan(tx.amount, hidden: hideAmounts)}',
                key: Key('$id-amount'),
                style: AppType.amountStyle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
