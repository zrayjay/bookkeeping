import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_overlay_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_type.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/floating_tab_bar_layout.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../core/money/money.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/category_budget.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/services/asset_calculator.dart';
import '../bills/bills_page.dart';
import '../settings/accounts_page.dart';
import '../settings/category_budgets_page.dart';

class AssetsPage extends ConsumerWidget {
  const AssetsPage({super.key, this.onOpenMonth});

  final ValueChanged<DateTime>? onOpenMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final transactions = ref.watch(transactionsProvider);
    final budgetFen = ref.watch(monthlyBudgetProvider).value ?? 0;
    final categoryBudgets =
        ref.watch(categoryBudgetProgressProvider).asData?.value ??
        const <CategoryBudgetProgress>[];

    if (accounts.hasError && !accounts.hasValue) {
      return AppError(
        message: '${accounts.error}',
        onRetry: () => ref.invalidate(accountsProvider),
      );
    }
    if (transactions.hasError && !transactions.hasValue) {
      return AppError(
        message: '${transactions.error}',
        onRetry: () => ref.invalidate(transactionsProvider),
      );
    }
    if (!accounts.hasValue || !transactions.hasValue) {
      return const AssetsPageSkeleton();
    }

    final accountItems = accounts.requireValue;
    final txItems = transactions.requireValue;
    final now = ref.watch(clockProvider).now();
    final monthStart = DateTime(now.year, now.month);
    final nextMonth = DateTime(now.year, now.month + 1);
    var expenseFen = 0;
    for (final tx in txItems) {
      if (tx.occurredAt.isBefore(monthStart) ||
          !tx.occurredAt.isBefore(nextMonth)) {
        continue;
      }
      if (tx.type == TransactionType.expense) expenseFen += tx.amount.fen;
      if (tx.type == TransactionType.refund) expenseFen -= tx.amount.fen;
    }
    final expense = Money.fromFen(expenseFen);
    final balances = const AssetCalculator().balances(
      accounts: accountItems,
      transactions: txItems,
    );
    final total = const AssetCalculator().total(balances);
    final budgetRatio = budgetFen <= 0
        ? 0.0
        : (expense.fen / budgetFen).clamp(0.0, 1.0);
    final remainingFen = budgetFen - expense.fen;
    final overspent = budgetFen > 0 && expense.fen > budgetFen;
    final hideAmounts = ref.watch(privacyHiddenProvider);

    return ColoredBox(
      color: AppTheme.canvas,
      child: SafeArea(
        bottom: false,
        child: RefreshScaffold(
          onRefresh: () async {
            ref.invalidate(accountsProvider);
            ref.invalidate(transactionsProvider);
            ref.invalidate(summaryProvider);
            ref.invalidate(monthlyBudgetProvider);
            ref.invalidate(categoryBudgetProgressProvider);
            try {
              await Future.wait([
                ref.read(accountsProvider.future),
                ref.read(transactionsProvider.future),
                ref.read(monthlyBudgetProvider.future),
                ref.read(categoryBudgetProgressProvider.future),
              ]);
            } catch (_) {
              rethrow;
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              FloatingTabBarLayout.contentInset(
                MediaQuery.paddingOf(context).bottom,
              ),
            ),
            children: [
              Row(
                children: [
                  Expanded(child: Text('资产', style: AppType.pageStyle())),
                  const PrivacyToggleButton(key: Key('assets-privacy-toggle')),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AccountsPage(),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      minimumSize: const Size(44, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '管理支付方式',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text('按已记账流水估算各支付方式结余', style: AppType.captionStyle()),
              const SizedBox(height: 18),
              _NetAssetCard(total: total, hideAmounts: hideAmounts),
              const SizedBox(height: 16),
              if (balances.isEmpty)
                const _EmptyAccountsCard()
              else
                ...balances.map(
                  (item) =>
                      _AccountBalanceCard(item: item, hideAmounts: hideAmounts),
                ),
              const SizedBox(height: 6),
              _BudgetCard(
                budgetFen: budgetFen,
                expense: expense,
                remainingFen: remainingFen,
                ratio: budgetRatio,
                overspent: overspent,
                hideAmounts: hideAmounts,
                onEdit: () => _editBudget(context, budgetFen),
              ),
              const SizedBox(height: 14),
              _CategoryBudgetCard(
                items: categoryBudgets,
                hideAmounts: hideAmounts,
                onManage: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CategoryBudgetsPage(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              _AnnualBillsEntry(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BillsPage(
                        onOpenMonth: (month) {
                          Navigator.of(context).pop();
                          onOpenMonth?.call(month);
                        },
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editBudget(BuildContext context, int currentFen) async {
    await showAppBottomSheet<int>(
      context: context,
      builder: (context) => _BudgetSheet(currentFen: currentFen),
    );
  }
}

const _negativeAmount = Color(0xFFE87868);
const _netAssetSurface = Color(0xFF111B2B);

class _NetAssetCard extends StatelessWidget {
  const _NetAssetCard({required this.total, required this.hideAmounts});

  final Money total;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final negative = total.fen < 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: _netAssetSurface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '净资产',
            style: AppType.captionStyle(
              color: const Color(0xB3FFFFFF),
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                privacyYuan(total, hidden: hideAmounts),
                maxLines: 1,
                style: AppType.displayStyle(
                  color: negative ? _negativeAmount : Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '当前所有支付账户余额合计',
            style: AppType.captionStyle(color: const Color(0x99FFFFFF)),
          ),
        ],
      ),
    );
  }
}

class _AccountBalanceCard extends StatelessWidget {
  const _AccountBalanceCard({required this.item, required this.hideAmounts});

  final AccountBalance item;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          AccountIconBadge(account: item.account, size: 40, iconSize: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              item.account.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: AppTheme.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 148),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                privacyYuan(item.balance, hidden: hideAmounts),
                maxLines: 1,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: _balanceColor(item.balance.fen),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyAccountsCard extends StatelessWidget {
  const _EmptyAccountsCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Text(
        '还没有支付方式，先去添加一个。',
        style: TextStyle(color: AppTheme.muted),
      ),
    );
  }
}

class _CategoryBudgetCard extends StatelessWidget {
  const _CategoryBudgetCard({
    required this.items,
    required this.hideAmounts,
    required this.onManage,
  });

  final List<CategoryBudgetProgress> items;
  final bool hideAmounts;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '分类预算',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(onPressed: onManage, child: const Text('管理')),
            ],
          ),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                '还没有分类预算。可以给餐饮、交通这些支出设每月上限。',
                style: TextStyle(
                  color: AppTheme.muted,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            )
          else
            for (final item in items.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(item.categoryName)),
                        Text(
                          '${privacyFen(item.spentFen, hidden: hideAmounts)} / ${privacyFen(item.budgetFen, hidden: hideAmounts)}',
                          style: TextStyle(
                            color: item.overspent
                                ? AppTheme.expense
                                : AppTheme.secondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: item.ratio,
                        minHeight: 6,
                        color: item.overspent
                            ? AppTheme.expense
                            : AppTheme.primary,
                        backgroundColor: AppTheme.chip,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.budgetFen,
    required this.expense,
    required this.remainingFen,
    required this.ratio,
    required this.overspent,
    required this.hideAmounts,
    required this.onEdit,
  });

  final int budgetFen;
  final Money expense;
  final int remainingFen;
  final double ratio;
  final bool overspent;
  final bool hideAmounts;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '本月预算',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppTheme.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  minimumSize: const Size(44, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(budgetFen > 0 ? '调整' : '设置'),
              ),
            ],
          ),
          if (budgetFen <= 0)
            const Padding(
              padding: EdgeInsets.only(right: 4, bottom: 2),
              child: Text(
                '设一个月度预算，首页会显示还能花多少。',
                style: TextStyle(color: AppTheme.muted, height: 1.4),
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '已使用',
                          style: TextStyle(color: AppTheme.muted, fontSize: 11),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            privacyYuan(expense, hidden: hideAmounts),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: overspent ? _negativeAmount : AppTheme.ink,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        '预算总额',
                        style: TextStyle(color: AppTheme.muted, fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        privacyFen(budgetFen, hidden: hideAmounts),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.secondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  backgroundColor: AppTheme.chip,
                  color: overspent ? _negativeAmount : AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              overspent
                  ? '已超支 ${privacyFen(-remainingFen, hidden: hideAmounts)}'
                  : '剩余预算 ${privacyFen(remainingFen, hidden: hideAmounts)}',
              style: TextStyle(
                color: overspent ? _negativeAmount : AppTheme.muted,
                fontSize: 11,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AnnualBillsEntry extends StatelessWidget {
  const _AnnualBillsEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(
            children: [
              _SoftIcon(icon: Icons.calendar_month_rounded),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  '查看账单',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: AppTheme.ink,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoftIcon extends StatelessWidget {
  const _SoftIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: AppTheme.primary, size: 20),
    );
  }
}

Color _balanceColor(int fen) {
  if (fen < 0) return _negativeAmount;
  if (fen == 0) return AppTheme.muted;
  return AppTheme.ink;
}

class _BudgetSheet extends ConsumerStatefulWidget {
  const _BudgetSheet({required this.currentFen});

  final int currentFen;

  @override
  ConsumerState<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<_BudgetSheet> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.currentFen <= 0
          ? ''
          : Money.fromFen(widget.currentFen).formatYuan(withSymbol: false),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final parsed = Money.parseYuan(_controller.text);
    if (parsed.isFailure) {
      setState(() => _error = parsed.failure.message);
      return;
    }
    if (parsed.requireValue.fen < 0) {
      setState(() => _error = '预算不能为负数');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(budgetStoreProvider)
          .saveMonthlyFen(parsed.requireValue.fen);
      ref.read(ledgerTickProvider.notifier).bump();
      if (!mounted) return;
      Navigator.pop(context, parsed.requireValue.fen);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return AppSheetScaffold(
      title: '本月预算',
      footer: Row(
        children: [
          Expanded(
            child: AppOverlayButton(
              label: '取消',
              onPressed: _saving ? null : () => Navigator.pop(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppOverlayButton(
              label: '保存',
              filled: true,
              loading: _saving,
              onPressed: _save,
            ),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '设置后，首页会显示本月预算进度。',
            style: TextStyle(fontSize: 14, color: colors.secondary),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: colors.ink,
            ),
            decoration: InputDecoration(
              labelText: '金额',
              prefixText: '¥  ',
              errorText: _error,
              filled: true,
              fillColor: colors.chip,
            ),
          ),
        ],
      ),
    );
  }
}
