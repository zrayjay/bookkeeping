import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../chat/assistant_avatar.dart';
import '../chat/assistant_profile_page.dart';
import '../chat/chat_faqs_page.dart';
import '../chat/chat_page.dart';
import '../chat/chat_skills_page.dart';
import '../inbox/inbox_page.dart';
import 'accounts_page.dart';
import 'categories_page.dart';
import 'import_page.dart';
import 'license_page.dart';
import 'logs_page.dart';
import 'migration_page.dart';
import 'model_settings_page.dart';
import 'update_page.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(modelSettingsProvider).asData?.value;
    final modelReady = settings?.isReady == true;
    final assistantName = modelReady
        ? (ref.watch(assistantProfileProvider).asData?.value.name ?? AssistantProfile.defaultName)
        : AssistantProfile.defaultName;
    final pendingCount = ref.watch(draftsProvider).asData?.value.length ?? 0;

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
          _Section(
            title: '账本',
            children: [
              _MenuRow(
                icon: Icons.inbox_rounded,
                tint: AppTheme.expense,
                title: '待确认',
                subtitle: pendingCount > 0 ? '有 $pendingCount 条识别结果待处理' : '金额或商户不确定的识别结果',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const InboxPage()),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.category_rounded,
                tint: AppTheme.primary,
                title: '分类管理',
                subtitle: '新增、编辑、排序或删除记账分类',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CategoriesPage()),
                  );
                },
              ),
              _MenuRow(
                icon: Icons.account_balance_wallet_rounded,
                tint: AppTheme.primary,
                title: '支付方式',
                subtitle: '新增、重命名、排序或删除支付方式',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AccountsPage()),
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
                  icon: Icons.chat_bubble_outline_rounded,
                  tint: AppTheme.primary,
                  title: assistantName,
                  subtitle: '用当前模型询问账本、收支和分类。',
                  leading: const AssistantAvatar(size: 42),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const ChatPage()),
                    );
                  },
                ),
              if (modelReady)
                _MenuRow(
                  icon: Icons.badge_outlined,
                  tint: AppTheme.primary,
                  title: '助手名字',
                  subtitle: '当前名字：$assistantName。可以改成你喜欢的称呼。',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const AssistantProfilePage()),
                    );
                  },
                ),
              if (modelReady)
                _MenuRow(
                  icon: Icons.help_outline_rounded,
                  tint: AppTheme.primary,
                  title: '常见问题',
                  subtitle: '维护聊天快捷提问，点击标签即可发送。',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const ChatFaqsPage()),
                    );
                  },
                ),
              if (modelReady)
                _MenuRow(
                  icon: Icons.extension_outlined,
                  tint: AppTheme.primary,
                  title: 'AI 技能',
                  subtitle: '开关查询、记账、分析、分类、常见问题和助手名字等聊天工具。',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const ChatSkillsPage()),
                    );
                  },
                ),
              _MenuRow(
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
                    MaterialPageRoute<void>(builder: (_) => const MigrationPage()),
                  );
                },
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
                    MaterialPageRoute<void>(builder: (_) => const AppLicensePage()),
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
                  if (i > 0) const Divider(height: 1, indent: 68, color: AppTheme.line),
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

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.leading,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          children: [
            leading ??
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
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: AppTheme.muted, height: 1.35)),
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
          ],
        ),
      ),
    );
  }
}
