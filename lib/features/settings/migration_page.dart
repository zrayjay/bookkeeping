import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/migration/ledger_backup.dart';
import 'migration_receive_page.dart';
import 'migration_send_page.dart';

class MigrationPage extends ConsumerStatefulWidget {
  const MigrationPage({super.key});

  @override
  ConsumerState<MigrationPage> createState() => _MigrationPageState();
}

class _MigrationPageState extends ConsumerState<MigrationPage> {
  BackupPreview? _preview;
  String? _error;
  bool _exporting = false;
  bool _picking = false;
  bool _restoring = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('数据迁移')),
      body: LoadingOverlay(
        visible: _exporting || _picking || _restoring,
        message: _restoring
            ? '正在恢复备份'
            : _exporting
                ? '正在导出备份'
                : '正在读取备份',
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Material(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              child: const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('手机之间可以直接迁移', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    SizedBox(height: 8),
                    Text(
                      '两台手机连接同一个 Wi-Fi，或由其中一台打开热点后，旧手机发送、新手机扫码即可接收。Android 和 iOS 可以互相迁移。文件里包含账单、分类、支付方式、待确认、预算和模型配置。API Key 不会传输，恢复后需要重新填写。',
                      style: TextStyle(fontSize: 12, color: AppTheme.secondary, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: '发送到另一台手机',
              icon: Icons.qr_code_rounded,
              filled: true,
              expand: true,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const MigrationSendPage()),
                );
              },
            ),
            const SizedBox(height: 10),
            AppButton(
              label: '从另一台手机接收',
              icon: Icons.qr_code_scanner_rounded,
              outlined: true,
              expand: true,
              onPressed: _receiveFromPhone,
            ),
            const SizedBox(height: 10),
            AppButton(
              label: '导出备份文件',
              icon: Icons.ios_share_rounded,
              outlined: true,
              expand: true,
              loading: _exporting,
              onPressed: _export,
            ),
            const SizedBox(height: 10),
            AppButton(
              label: '选择备份文件',
              icon: Icons.folder_open_rounded,
              outlined: true,
              expand: true,
              loading: _picking,
              onPressed: _pick,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppTheme.expense, height: 1.4)),
            ],
            if (_preview != null) ...[
              const SizedBox(height: 16),
              _PreviewCard(preview: _preview!),
              const SizedBox(height: 16),
              AppButton(
                label: '恢复这份备份',
                filled: true,
                expand: true,
                loading: _restoring,
                onPressed: _restore,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final exporter = ref.read(exportLedgerBackupProvider);
      final result = await exporter.call();
      if (result.isFailure) {
        setState(() => _error = result.failure.message);
        return;
      }
      final now = DateTime.now();
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, exporter.fileName(now)));
      await file.writeAsBytes(result.requireValue, flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json', name: exporter.fileName(now))],
        subject: '记账备份',
      );
    } catch (error, stack) {
      await AppLog.error('migration', '分享备份失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() => _error = '导出失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _receiveFromPhone() async {
    final picked = await Navigator.of(context).push<PickedBackupFile>(
      MaterialPageRoute(builder: (_) => const MigrationReceivePage()),
    );
    if (picked == null || !mounted) return;
    final preview = ref.read(previewLedgerBackupProvider).call(picked);
    if (preview.isFailure) {
      setState(() {
        _preview = null;
        _error = preview.failure.message;
      });
      return;
    }
    setState(() {
      _error = null;
      _preview = preview.requireValue;
    });
  }

  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final picked = await ref.read(backupFilePickerProvider).pick();
      if (picked == null) return;
      final preview = ref.read(previewLedgerBackupProvider).call(picked);
      if (!mounted) return;
      if (preview.isFailure) {
        setState(() {
          _preview = null;
          _error = preview.failure.message;
        });
        return;
      }
      setState(() => _preview = preview.requireValue);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    } catch (error, stack) {
      await AppLog.error('migration', '读取备份失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() => _error = '读取备份失败，请换一个文件再试');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _restore() async {
    final preview = _preview;
    if (preview == null) return;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '恢复备份',
      message: '恢复后会替换当前账本、分类、支付方式、预算和模型配置。这个操作不能撤销。',
      confirmLabel: '恢复',
      destructive: true,
    );
    if (!confirmed) return;
    setState(() => _restoring = true);
    try {
      final result = await ref.read(restoreLedgerBackupProvider).call(preview.backup);
      if (!mounted) return;
      if (result.isFailure) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.failure.message)));
        return;
      }
      ref.read(ledgerTickProvider.notifier).bump();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('备份已恢复')));
      Navigator.of(context).pop();
    } catch (error, stack) {
      await AppLog.error('migration', '恢复备份失败', error: error, stackTrace: stack);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('恢复备份失败，请稍后重试')));
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.preview});

  final BackupPreview preview;

  @override
  Widget build(BuildContext context) {
    final backup = preview.backup;
    final platform = backup.platform.isEmpty ? '未知平台' : backup.platform;
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(preview.fileName, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '来自 $platform · ${DateFormat('yyyy-MM-dd HH:mm').format(backup.exportedAt.toLocal())}',
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
            const SizedBox(height: 10),
            Text('账单 ${preview.transactionCount} 笔 · 分类 ${preview.categoryCount} 个 · 支付方式 ${preview.accountCount} 个 · 待确认 ${preview.draftCount} 条'),
            const SizedBox(height: 4),
            Text(
              '预算 ${(backup.budgetFen / 100).toStringAsFixed(2)} 元',
              style: const TextStyle(fontSize: 11, color: AppTheme.secondary),
            ),
          ],
        ),
      ),
    );
  }
}
