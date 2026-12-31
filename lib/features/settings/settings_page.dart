import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/ledger_csv_share.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_type.dart';
import '../../app/widgets/app_toast.dart';
import '../../app/widgets/floating_tab_bar_layout.dart';
import '../chat/chat_faqs_page.dart';
import '../chat/chat_skills_page.dart';
import '../ledger/import_history_page.dart';
import '../ledger/ledger_manage_page.dart';
import '../ledger/recurring_page.dart';
import 'accounts_page.dart';
import 'auto_backup_page.dart';
import 'categories_page.dart';
import 'category_budgets_page.dart';
import 'import_page.dart';
import 'license_page.dart';
import 'logs_page.dart';
import 'migration_page.dart';
import 'model_settings_page.dart';
import 'update_page.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    final exporter = ref.read(exportLedgerCsvProvider);
    final result = await exporter.call();
    if (!context.mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    try {
      await shareLedgerCsvFile(
        context: context,
        exporter: exporter,
        bytes: result.requireValue,
      );
    } catch (_) {
      if (!context.mounted) return;
      showAppToast(context, '导出流水失败', tone: AppToastTone.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(modelSettingsProvider).asData?.value;
    final modelReady = settings?.isReady == true;

    return ColoredBox(
      color: AppTheme.canvas,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 12,
          20,
          FloatingTabBarLayout.contentInset(
            MediaQuery.paddingOf(context).bottom,
          ),
        ),
        children: [
          Text('我的', style: AppType.pageStyle()),
          const SizedBox(height: 6),
          Text(
            modelReady ? '已接入模型，截图会先交给模型识别。' : '账本留在这台设备上，识别默认在本地完成。',
            style: const TextStyle(color: AppTheme.secondary),
          ),
          const SizedBox(height: 18),
          _Section(
            title: '账本',
            children: [
              _MenuRow(
                icon: Icons.category_rounded,
                tint: AppTheme.primary,
                title: '分类管理',
                subtitle: '新增、编辑、排序或删除记账分类',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CategoriesPage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.account_balance_wallet_rounded,
                tint: AppTheme.primary,
                title: '支付方式',
                subtitle: '新增、编辑图标、排序或删除支付方式',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AccountsPage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.history_rounded,
                tint: AppTheme.primary,
                title: '导入记录',
                subtitle: '查看每次导入，并撤销还没改过的账单',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ImportHistoryPage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.fact_check_outlined,
                tint: AppTheme.primary,
                title: '账单整理',
                subtitle: '搜索、筛选、多选后批量删除或改分类',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LedgerManagePage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.event_repeat_rounded,
                tint: AppTheme.primary,
                title: '周期账',
                subtitle: '房租、会员、工资等到期提醒或自动入账',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RecurringPage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.pie_chart_outline_rounded,
                tint: AppTheme.copper,
                title: '分类预算',
                subtitle: '给支出分类设置每月上限',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CategoryBudgetsPage(),
                    ),
                  );
                },
              ),
            ],
          ),
          _Section(
            title: '助手',
            children: [
              if (modelReady)
                _MenuRow(
                  icon: Icons.help_outline_rounded,
                  tint: AppTheme.primary,
                  title: '常见问题',
                  subtitle: '维护聊天快捷提问，点击标签即可发送。',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ChatFaqsPage(),
                      ),
                    );
                  },
                ),
              if (modelReady)
                _MenuRow(
                  icon: Icons.extension_outlined,
                  tint: AppTheme.primary,
                  title: 'AI 技能',
                  subtitle: '开关聊天可以调用的工具。',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ChatSkillsPage(),
                      ),
                    );
                  },
                ),
              _MenuRow(
                icon: Icons.auto_awesome_rounded,
                tint: AppTheme.primary,
                title: '模型识别',
                subtitle: modelReady
                    ? '当前模型：${settings!.model}'
                    : '可选。接入后走模型识别，不接入则用本地 OCR。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ModelSettingsPage(),
                    ),
                  );
                },
              ),
            ],
          ),
          _Section(
            title: '数据',
            children: [
              _MenuRow(
                icon: Icons.upload_file_rounded,
                tint: AppTheme.primary,
                title: '导入账单',
                subtitle: '可分别导入微信账单、支付宝账单，或记账模板。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const ImportPage()),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.phonelink_setup_rounded,
                tint: AppTheme.income,
                title: '数据迁移',
                subtitle: '手机扫码直传，或用备份文件迁移。Android 和 iOS 可以互相迁移。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MigrationPage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.backup_rounded,
                tint: AppTheme.primary,
                title: '自动备份',
                subtitle: '按间隔把账本备份到本机，并提醒你及时备份',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AutoBackupPage(),
                    ),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.table_view_rounded,
                tint: AppTheme.primary,
                title: '导出流水',
                subtitle: '导出 CSV，方便用表格软件打开',
                onTap: () => _exportCsv(context, ref),
              ),
            ],
          ),
          _Section(
            title: '隐私',
            children: [
              _PrivacySwitchRow(
                hidden: ref.watch(privacyHiddenProvider),
                onChanged: (hidden) =>
                    ref.read(privacyHiddenProvider.notifier).setHidden(hidden),
              ),
            ],
          ),
          _Section(
            title: '应用',
            children: [
              _MenuRow(
                icon: Icons.system_update_rounded,
                tint: AppTheme.primary,
                title: '版本更新',
                subtitle: '检查 GitHub 上发布的最新 Release',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const UpdatePage()),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.receipt_long_rounded,
                tint: AppTheme.copper,
                title: '运行日志',
                subtitle: '查看本机日志。最多保留 800 条，文件不超过 256 KB。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LogsPage()),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.gavel_rounded,
                tint: AppTheme.primary,
                title: '使用许可',
                subtitle: '仅授权非商业使用，完整条款见 PolyForm Noncommercial 1.0.0。',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AppLicensePage(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted,
              ),
            ),
          ),
          Material(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 68, color: AppTheme.line),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacySwitchRow extends StatelessWidget {
  const _PrivacySwitchRow({required this.hidden, required this.onChanged});

  final bool hidden;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: AppTheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '隐藏金额',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  '开启后，页面上的金额显示为 ****，避免别人偷看。',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('settings-privacy-switch'),
            value: hidden,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: tint, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.muted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
          ],
        ),
      ),
    );
  }
}
