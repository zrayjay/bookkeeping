import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_toast.dart';
import '../../domain/migration/auto_backup.dart';

class AutoBackupPage extends ConsumerStatefulWidget {
  const AutoBackupPage({super.key});

  @override
  ConsumerState<AutoBackupPage> createState() => _AutoBackupPageState();
}

class _AutoBackupPageState extends ConsumerState<AutoBackupPage> {
  bool _busy = false;
  List<LocalBackupFile> _files = const [];

  @override
  void initState() {
    super.initState();
    _reloadFiles();
  }

  Future<void> _reloadFiles() async {
    try {
      final files = await ref.read(localBackupArchiveProvider).list();
      if (mounted) setState(() => _files = files);
    } catch (_) {
      if (mounted) setState(() => _files = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(autoBackupSettingsProvider).asData?.value ?? const AutoBackupSettings();
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('自动备份')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Material(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('到期自动备份'),
                  subtitle: const Text('备份文件留在本机，最多保留 5 份'),
                  value: settings.enabled,
                  onChanged: _busy ? null : (value) => _save(enabled: value, intervalDays: settings.intervalDays),
                ),
                const Divider(height: 1, color: AppTheme.line),
                ListTile(
                  title: const Text('备份间隔'),
                  subtitle: Text('每 ${settings.intervalDays} 天'),
                  trailing: DropdownButton<int>(
                    value: {1, 3, 7, 14, 30}.contains(settings.intervalDays) ? settings.intervalDays : 7,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('每天')),
                      DropdownMenuItem(value: 3, child: Text('每 3 天')),
                      DropdownMenuItem(value: 7, child: Text('每周')),
                      DropdownMenuItem(value: 14, child: Text('每 14 天')),
                      DropdownMenuItem(value: 30, child: Text('每月')),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              _save(enabled: settings.enabled, intervalDays: value);
                            }
                          },
                  ),
                ),
                const Divider(height: 1, color: AppTheme.line),
                ListTile(
                  title: const Text('上次备份'),
                  subtitle: Text(
                    settings.lastBackupAt == null
                        ? '还没有备份过'
                        : DateFormat('yyyy年M月d日 HH:mm').format(settings.lastBackupAt!),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _backupNow,
              child: Text(_busy ? '正在备份' : '立即备份到本机'),
            ),
          ),
          const SizedBox(height: 20),
          const Text('本机备份', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_files.isEmpty)
            const Text('还没有本地备份文件。', style: TextStyle(color: AppTheme.muted))
          else
            for (final file in _files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(file.fileName),
                subtitle: Text(
                  '${DateFormat('yyyy-MM-dd HH:mm').format(file.createdAt)} · ${(file.bytes / 1024).toStringAsFixed(1)} KB',
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _save({required bool enabled, required int intervalDays}) async {
    final result = await ref.read(saveAutoBackupSettingsProvider).call(
          enabled: enabled,
          intervalDays: intervalDays,
        );
    if (!mounted) return;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
  }

  Future<void> _backupNow() async {
    setState(() => _busy = true);
    final result = await ref.read(runAutoBackupProvider).call(force: true);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    await _reloadFiles();
    if (!mounted) return;
    showAppToast(context, '已备份到本机', tone: AppToastTone.success);
  }
}
