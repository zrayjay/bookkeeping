import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/app_version.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../domain/update/entities/update_check.dart';

class UpdatePage extends ConsumerStatefulWidget {
  const UpdatePage({super.key});

  @override
  ConsumerState<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends ConsumerState<UpdatePage> {
  bool _checking = false;
  bool _downloading = false;
  String? _error;
  UpdateCheck? _result;
  double? _progress;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    if (_checking || _downloading) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final result = await ref.read(checkAppUpdateProvider).call();
    if (!mounted) return;
    result.fold(
      (check) {
        setState(() {
          _checking = false;
          _result = check;
        });
      },
      (failure) {
        setState(() {
          _checking = false;
          _error = failure.message;
        });
      },
    );
  }

  bool get _installsApk => ref.read(platformCapabilitiesProvider).supportsInAppPackageInstall;

  Future<void> _downloadAndInstall() async {
    final release = _result?.release;
    if (release == null || _downloading) return;
    if (!_installsApk || !release.hasApk) {
      if (release.htmlUrl.isNotEmpty) {
        await ref.read(updateInstallerProvider).openUrl(release.htmlUrl);
      }
      return;
    }
    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });
    final downloaded = await ref.read(downloadAppUpdateProvider).call(
      release,
      onProgress: (received, total) {
        if (!mounted || total == null || total <= 0) return;
        setState(() => _progress = received / total);
      },
    );
    if (!mounted) return;
    if (downloaded.isFailure) {
      setState(() {
        _downloading = false;
        _error = downloaded.failure.message;
      });
      return;
    }
    final installed = await ref.read(installAppUpdateProvider).call(downloaded.requireValue);
    if (!mounted) return;
    setState(() => _downloading = false);
    if (installed.isFailure) {
      setState(() => _error = installed.failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final check = _result;
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('版本更新')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('当前版本', style: TextStyle(color: AppTheme.secondary)),
                const SizedBox(height: 6),
                Text(
                  AppVersion.current,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.ink),
                ),
                const SizedBox(height: 8),
                Text(
                  _statusText(check),
                  style: const TextStyle(color: AppTheme.secondary, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: '检查更新',
            outlined: true,
            expand: true,
            loading: _checking,
            onPressed: _checking || _downloading ? null : _check,
          ),
          if (check?.hasUpdate == true) ...[
            const SizedBox(height: 12),
            AppButton(
              label: _installsApk && check!.release!.hasApk ? '下载并安装' : '打开发布页',
              filled: true,
              expand: true,
              loading: _downloading,
              onPressed: _downloading ? null : _downloadAndInstall,
            ),
          ],
          if (_downloading && _progress != null) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _progress!.clamp(0, 1),
              color: AppTheme.primary,
              backgroundColor: AppTheme.primarySoft,
            ),
            const SizedBox(height: 6),
            Text(
              '正在下载 ${((_progress ?? 0) * 100).clamp(0, 100).toStringAsFixed(0)}%',
              style: const TextStyle(color: AppTheme.secondary),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppTheme.expense, height: 1.4)),
          ],
          if (check?.release != null) ...[
            const SizedBox(height: 18),
            Text(
              '最新版本 ${check!.release!.version}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (check.release!.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(check.release!.notes, style: const TextStyle(color: AppTheme.secondary, height: 1.45)),
            ],
          ],
        ],
      ),
    );
  }

  String _statusText(UpdateCheck? check) {
    if (_checking) return '正在检查 GitHub 上的最新 Release';
    if (check == null) return '打开后会检查 GitHub 发布的最新版本';
    if (!check.hasRelease) return '没有找到可用的 Release。请确认仓库已公开，并且已经发布最新版本。';
    if (check.hasUpdate) {
      return _installsApk
          ? '发现新版本 ${check.release!.version}，可以下载安装'
          : '发现新版本 ${check.release!.version}，请打开发布页更新';
    }
    return '已经是最新版本';
  }
}
