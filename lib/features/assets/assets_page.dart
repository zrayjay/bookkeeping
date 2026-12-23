import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_overlay_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../core/money/money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/services/asset_calculator.dart';
import '../bills/bills_page.dart';
import '../settings/accounts_page.dart';

class AssetsPage extends ConsumerWidget {
  const AssetsPage({super.key, this.onOpenMonth});

  final ValueChanged<DateTime>? onOpenMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final transactions = ref.watch(transactionsProvider);
    final budgetFen = ref.watch(monthlyBudgetProvider).value ?? 0;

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
        final now = DateTime.now();
        final monthStart = DateTime(now.year, now.month);
        final nextMonth = DateTime(now.year, now.month + 1);
        var expenseFen = 0;
        for (final tx in txItems) {
          if (tx.occurredAt.isBefore(monthStart) || !tx.occurredAt.isBefore(nextMonth)) continue;
          if (tx.type == TransactionType.expense) expenseFen += tx.amount.fen;
          if (tx.type == TransactionType.refund) expenseFen -= tx.amount.fen;
        }
        final expense = Money.fromFen(expenseFen);
        final balances = const AssetCalculator().balances(accounts: accountItems, transactions: txItems);
        final total = const AssetCalculator().total(balances);
        final budgetRatio = budgetFen <= 0 ? 0.0 : (expense.fen / budgetFen).clamp(0.0, 1.0);

        return ColoredBox(
          color: AppTheme.canvas,
          child: RefreshScaffold(
            onRefresh: () async {
              ref.invalidate(accountsProvider);
              ref.invalidate(transactionsProvider);
              ref.invalidate(summaryProvider);
              ref.invalidate(monthlyBudgetProvider);
              try {
                await Future.wait([
                  ref.read(accountsProvider.future),
                  ref.read(transactionsProvider.future),
                  ref.read(monthlyBudgetProvider.future),
                ]);
              } catch (_) {
                rethrow;
              }
            },
            child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 20, MediaQuery.paddingOf(context).bottom + 108),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('资产', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const AccountsPage()),
                      );
                    },
                    child: const Text('管理账户'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text('按已记账流水估算各账户结余', style: TextStyle(color: AppTheme.secondary)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.ink,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('净资产', style: TextStyle(color: Color(0xCCFFFFFF))),
                    const SizedBox(height: 6),
                    Text(
                      total.formatYuan(withSymbol: false),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ...balances.map((item) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppTheme.primarySoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.account_balance_wallet_rounded, color: AppTheme.primary, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(item.account.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text(
                        item.balance.formatYuan(withSymbol: false),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: item.balance.fen < 0 ? AppTheme.expense : AppTheme.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('本月预算', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const Spacer(),
                        TextButton(
                          onPressed: () => _editBudget(context, budgetFen),
                          child: Text(budgetFen > 0 ? '调整' : '设置'),
                        ),
                      ],
                    ),
                    if (budgetFen <= 0)
                      const Text('设一个月度预算，首页会显示还能花多少。', style: TextStyle(color: AppTheme.secondary))
                    else ...[
                      Text(
                        '已用 ${expense.formatYuan(withSymbol: false)} / ${Money.fromFen(budgetFen).formatYuan(withSymbol: false)}',
                        style: const TextStyle(color: AppTheme.secondary),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: budgetRatio,
                          minHeight: 8,
                          backgroundColor: AppTheme.chip,
                          color: budgetRatio >= 1 ? AppTheme.expense : AppTheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: '查看年度账单',
                outlined: true,
                expand: true,
                onPressed: () {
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
        );
  }

  Future<void> _editBudget(BuildContext context, int currentFen) async {
    await showAppBottomSheet<int>(
      context: context,
      builder: (context) => _BudgetSheet(currentFen: currentFen),
    );
  }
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
      text: widget.currentFen <= 0 ? '' : Money.fromFen(widget.currentFen).formatYuan(withSymbol: false),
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
      await ref.read(budgetStoreProvider).saveMonthlyFen(parsed.requireValue.fen);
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
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: colors.ink),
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
