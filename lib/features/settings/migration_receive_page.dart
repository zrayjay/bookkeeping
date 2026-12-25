import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/migration/ledger_backup.dart';
import '../../domain/migration/migration_endpoint.dart';
import '../../infrastructure/migration/lan_backup_transfer.dart';

class MigrationReceivePage extends StatefulWidget {
  const MigrationReceivePage({super.key});

  @override
  State<MigrationReceivePage> createState() => _MigrationReceivePageState();
}

class _MigrationReceivePageState extends State<MigrationReceivePage> {
  final _scanner = MobileScannerController();
  final _host = TextEditingController();
  final _port = TextEditingController();
  final _token = TextEditingController();
  bool _handling = false;
  bool _manual = false;
  String? _error;

  @override
  void dispose() {
    _scanner.dispose();
    _host.dispose();
    _port.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('从另一台手机接收'),
        actions: [
          TextButton(
            onPressed: _handling
                ? null
                : () async {
                    final nextManual = !_manual;
                    if (nextManual) {
                      await _scanner.stop();
                    } else {
                      await _scanner.start();
                    }
                    if (!mounted) return;
                    setState(() => _manual = nextManual);
                  },
            child: Text(_manual ? '扫码' : '手动输入'),
          ),
        ],
      ),
      body: LoadingOverlay(
        visible: _handling,
        message: '正在接收备份',
        child: _manual ? _buildManual() : _buildScanner(),
      ),
    );
  }

  Widget _buildScanner() {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Text(
            '对准旧手机上的迁移二维码。两台手机需要连接同一个 Wi-Fi，或由其中一台打开热点。如果系统询问本地网络权限，请选择允许。扫码失败时可以改用备份文件。',
            style: TextStyle(fontSize: 12, color: AppTheme.secondary, height: 1.45),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: MobileScanner(
                controller: _scanner,
                onDetect: _onDetect,
                placeholderBuilder: (_) => const ColoredBox(
                  color: Color(0xFF111827),
                  child: Center(
                    child: Text('正在打开相机', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
                errorBuilder: (context, error) => const ColoredBox(
                  color: AppTheme.surface,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        '无法打开相机，请改用手动输入。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.secondary, height: 1.45),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Text(_error!, style: const TextStyle(color: AppTheme.expense)),
          ),
      ],
    );
  }

  Widget _buildManual() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const Text(
          '如果无法扫码，可输入旧手机发送页上显示的地址和校验码。',
          style: TextStyle(fontSize: 12, color: AppTheme.secondary, height: 1.45),
        ),
        const SizedBox(height: 12),
        TextField(controller: _host, decoration: const InputDecoration(labelText: '地址')),
        const SizedBox(height: 12),
        TextField(
          controller: _port,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '端口'),
        ),
        const SizedBox(height: 12),
        TextField(controller: _token, decoration: const InputDecoration(labelText: '校验码')),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppTheme.expense)),
        ],
        const SizedBox(height: 16),
        AppButton(
          label: '开始接收',
          filled: true,
          expand: true,
          loading: _handling,
          onPressed: () {
            final endpoint = MigrationEndpoint.fromManual(
              host: _host.text,
              port: _port.text,
              token: _token.text,
            );
            if (endpoint == null) {
              setState(() => _error = '请填写完整的地址、端口和校验码');
              return;
            }
            _download(endpoint);
          },
        ),
      ],
    );
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    final raw = capture.barcodes
        .map((item) => item.rawValue)
        .whereType<String>()
        .firstWhere((item) => item.isNotEmpty, orElse: () => '');
    if (raw.isEmpty) return;
    final endpoint = MigrationEndpoint.tryParse(raw);
    if (endpoint == null) {
      const message = '这不是迁移二维码，请扫描旧手机上的二维码';
      if (_error != message) {
        setState(() => _error = message);
      }
      return;
    }
    await _download(endpoint);
  }

  Future<void> _download(MigrationEndpoint endpoint) async {
    setState(() {
      _handling = true;
      _error = null;
    });
    await _scanner.stop();
    final result = await const LanBackupClient().download(endpoint);
    if (!mounted) return;
    if (result.isFailure) {
      setState(() {
        _handling = false;
        _error = result.failure.message;
      });
      if (!_manual) {
        await _scanner.start();
      }
      return;
    }
    Navigator.of(context).pop(
      PickedBackupFile(name: '来自另一台手机', bytes: result.requireValue),
    );
  }
}
