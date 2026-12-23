import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../inbox/inbox_page.dart';
import 'accounts_page.dart';
import 'categories_page.dart';
import 'import_page.dart';
import 'logs_page.dart';
import 'migration_page.dart';
import 'model_settings_page.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(modelSettingsProvider).asData?.value;
    final modelReady = settings?.isReady == true;
    return ColoredBox(
      color: AppTheme.canvas,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 20, MediaQuery.paddingOf(context).bottom + 108),
        children: [
          const Text(
            '我的',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.ink),
          ),
          const SizedBox(height: 6),
          Text(
            modelReady ? '已接入模型，截图会先交给模型识别。' : '账本留在这台设备上，识别默认在本地完成。',
            style: const TextStyle(color: AppTheme.secondary),
          ),
          const SizedBox(height: 18),
          _MenuCard(
            icon: Icons.category_rounded,
            tint: AppTheme.primary,
            title: '分类管理',
            subtitle: '新增、重命名、排序或删除记账分类',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CategoriesPage()),
              );
            },
          ),
          _MenuCard(
            icon: Icons.account_balance_wallet_rounded,
            tint: AppTheme.primary,
            title: '账户管理',
            subtitle: '新增、重命名、排序或删除资金账户',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AccountsPage()),
              );
            },
          ),
          _MenuCard(
            icon: Icons.upload_file_rounded,
            tint: AppTheme.primary,
            title: '导入账单',
            subtitle: '用 Excel 或 CSV 批量导入。支持模板，以及微信、支付宝导出账单。',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ImportPage()),
              );
            },
          ),
          _MenuCard(
            icon: Icons.phonelink_setup_rounded,
            tint: AppTheme.income,
            title: '数据迁移',
            subtitle: '手机扫码直传，或用备份文件迁移。Android 和 iOS 可以互相迁移。',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const MigrationPage()),
              );
            },
          ),
          _MenuCard(
            icon: Icons.inbox_rounded,
            tint: AppTheme.expense,
            title: '待确认',
            subtitle: '金额或商户不确定的识别结果',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const InboxPage()),
              );
            },
          ),
          _MenuCard(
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
          _MenuCard(
            icon: Icons.auto_awesome_rounded,
            tint: AppTheme.primary,
            title: '模型识别',
            subtitle: modelReady ? '当前模型：${settings!.model}' : '可选。接入后走模型识别，不接入则用本地 OCR。',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ModelSettingsPage()),
              );
            },
          ),
          const _MenuCard(
            icon: Icons.document_scanner_rounded,
            tint: AppTheme.copper,
            title: '截图记账',
            subtitle: '付款完成后截取回执，再从首页识别截图。',
          ),
          _MenuCard(
            icon: Icons.shield_rounded,
            tint: AppTheme.income,
            title: '识别方式',
            subtitle: modelReady ? '当前使用模型识别。截图会发送到你配置的接口。' : '当前使用本地 OCR，临时图片用完即删。',
          ),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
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
                      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.muted, height: 1.35)),
                    ],
                  ),
                ),
                if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
