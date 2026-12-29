import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/money/privacy_money.dart';
import '../../core/logging/log_entry.dart';
import '../../core/logging/log_level.dart';
import '../../core/logging/log_limits.dart';
import '../../core/widgets/loading/app_loading.dart';

class LogsPage extends ConsumerStatefulWidget {
  const LogsPage({super.key});

  @override
  ConsumerState<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends ConsumerState<LogsPage> {
  LogLevel? _level;

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(logsProvider);
    final hideAmounts = ref.watch(privacyHiddenProvider);
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('运行日志'),
        actions: [
          IconButton(
            tooltip: '复制',
            onPressed: logs.asData?.value.isEmpty ?? true ? null : _copy,
            icon: const Icon(Icons.copy_rounded),
          ),
          IconButton(
            tooltip: '清空',
            onPressed: logs.asData?.value.isEmpty ?? true ? null : _clear,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: _buildBody(logs, hideAmounts: hideAmounts),
    );
  }

  Widget _buildBody(
    AsyncValue<List<LogEntry>> logs, {
    required bool hideAmounts,
  }) {
    if (logs.hasError && !logs.hasValue) {
      return AppError(
        message: '${logs.error}',
        onRetry: () => ref.invalidate(logsProvider),
      );
    }
    if (!logs.hasValue) {
      return const SkeletonList();
    }
    final items = logs.requireValue
        .where((item) => _level == null || item.level == _level)
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '只保留最近 ${LogLimits.maxLines} 条，文件不超过 ${LogLimits.maxFileBytes ~/ 1024} KB。超出后会丢掉最旧记录。',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  _FilterChip(
                    label: '全部',
                    selected: _level == null,
                    onTap: () => setState(() => _level = null),
                  ),
                  _FilterChip(
                    label: '信息',
                    selected: _level == LogLevel.info,
                    onTap: () => setState(() => _level = LogLevel.info),
                  ),
                  _FilterChip(
                    label: '警告',
                    selected: _level == LogLevel.warn,
                    onTap: () => setState(() => _level = LogLevel.warn),
                  ),
                  _FilterChip(
                    label: '错误',
                    selected: _level == LogLevel.error,
                    onTap: () => setState(() => _level = LogLevel.error),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const AppEmpty(
                  icon: Icons.receipt_long_rounded,
                  title: '还没有日志',
                  message: '记账、识别和异常会记在这里，方便排查问题。',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) =>
                      _LogTile(entry: items[index], hideAmounts: hideAmounts),
                ),
        ),
      ],
    );
  }

  Future<void> _copy() async {
    final text = await ref.read(appLogStoreProvider).exportText();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showAppToast(context, '日志已复制', tone: AppToastTone.success);
  }

  Future<void> _clear() async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '清空日志',
      message: '清空后无法恢复，确定删除本机运行日志吗？',
      confirmLabel: '清空',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(appLogStoreProvider).clear();
    ref.read(logTickProvider.notifier).bump();
    if (!mounted) return;
    showAppToast(context, '日志已清空', tone: AppToastTone.success);
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.entry, required this.hideAmounts});

  final LogEntry entry;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final color = switch (entry.level) {
      LogLevel.info => AppTheme.primary,
      LogLevel.warn => AppTheme.copper,
      LogLevel.error => AppTheme.expense,
    };
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    entry.level.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.tag,
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ),
                Text(
                  DateFormat('MM-dd HH:mm:ss').format(entry.time),
                  style: const TextStyle(fontSize: 10, color: AppTheme.muted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              privacyText(entry.message, hidden: hideAmounts),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
              ),
            ),
            if (entry.detail != null && entry.detail!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                privacyText(entry.detail!, hidden: hideAmounts),
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.secondary,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
