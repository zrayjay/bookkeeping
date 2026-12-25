import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';

/// 先走系统 url_launcher；只有 Android 在失败时再退回原生打开链接通道。
class UrlLauncherOpener {
  const UrlLauncherOpener({MethodChannel? androidChannel})
      : _androidChannel = androidChannel ?? const MethodChannel('bookkeeping/update');

  final MethodChannel _androidChannel;

  Future<Result<void>> open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return const Failure(AppFailure(FailureCode.updateFailed, '无法打开链接'));
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened) {
        return const Success(null);
      }
    } catch (_) {
      // Android 继续尝试备用通道，其他平台直接失败。
    }
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const Failure(AppFailure(FailureCode.updateFailed, '无法打开链接'));
    }
    try {
      await _androidChannel.invokeMethod<void>('openUrl', {'url': url});
      return const Success(null);
    } catch (error) {
      return Failure(AppFailure(FailureCode.updateFailed, '无法打开链接：$error'));
    }
  }
}
