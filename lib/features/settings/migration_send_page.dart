import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/migration/migration_endpoint.dart';
import '../../infrastructure/migration/lan_backup_transfer.dart';

class MigrationSendPage extends ConsumerStatefulWidget {
  const MigrationSendPage({super.key});

  @override
  ConsumerState<MigrationSendPage> createState() => _MigrationSendPageState();
}

class _MigrationSendPageState extends ConsumerState<MigrationSendPage> {
  final _server = LanBackupServer();
  StreamSubscription<void>? _downloadSub;
  MigrationEndpoint? _endpoint;
  String? _error;
  bool _starting = true;
  bool _received = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _downloadSub?.cancel();
    _server.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
      _received = false;
    });
    try {
      final exported = await ref.read(exportLedgerBackupProvider).call();
      if (exported.isFailure) {
        setState(() {
          _starting = false;
          _error = exported.failure.message;
        });
        return;
      }
      final endpoint = await _server.start(exported.requireValue);
      if (!mounted) {
        await _server.stop();
        return;
      }
      await _downloadSub?.cancel();
      _downloadSub = _server.downloaded.listen((_) {
        if (mounted) setState(() => _received = true);
      });
      setState(() {
        _endpoint = endpoint;
        _starting = false;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = failure.message;
      });
    } catch (error, stack) {
      await AppLog.error('migration', '开启发起迁移失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = '无法开始发送，请检查网络后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('发送到另一台手机')),
      body: LoadingOverlay(
        visible: _starting,
        message: '正在准备迁移',
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Material(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  children: [
                    const Text(
                      '请让另一台手机打开「从另一台手机接收」，扫描下方二维码。两台手机需要连接同一个 Wi-Fi，或由其中一台打开热点。',
                      style: TextStyle(fontSize: 13, color: AppTheme.secondary, height: 1.45),
                    ),
                    const SizedBox(height: 16),
                    if (_endpoint != null)
                      QrImageView(
                        data: _endpoint!.toQrPayload(),
                        size: 220,
                        backgroundColor: Colors.white,
                      ),
                    if (_endpoint != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        '${_endpoint!.host}:${_endpoint!.port}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '校验码 ${_endpoint!.token}',
                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      _received ? '另一台手机已接收备份，可返回。' : '正在等待另一台手机扫码…',
                      style: TextStyle(
                        color: _received ? AppTheme.income : AppTheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppTheme.expense, height: 1.4)),
              const SizedBox(height: 12),
              AppButton(label: '重试', filled: true, expand: true, onPressed: _start),
            ],
          ],
        ),
      ),
    );
  }
}
