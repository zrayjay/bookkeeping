import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/update/entities/app_release.dart';
import '../../domain/update/ports/update_installer.dart';

class DeviceUpdateInstaller implements UpdateInstaller {
  DeviceUpdateInstaller({http.Client? client}) : _client = client ?? http.Client();

  static const _channel = MethodChannel('bookkeeping/update');

  final http.Client _client;

  @override
  Future<Result<String>> downloadApk(
    AppRelease release, {
    void Function(int received, int? total)? onProgress,
  }) async {
    if (!release.hasApk) {
      return const Failure(AppFailure(FailureCode.updateFailed, '这个 Release 没有可安装的 APK'));
    }
    try {
      final request = http.Request('GET', Uri.parse(release.apkUrl));
      request.headers['User-Agent'] = 'bookkeeping-app';
      request.headers['Accept'] = 'application/octet-stream';
      final response = await _client.send(request).timeout(const Duration(minutes: 3));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await AppLog.warn('update', '下载安装包失败，接口返回 ${response.statusCode}');
        return Failure(
          AppFailure(FailureCode.updateFailed, '下载安装包失败，接口返回 ${response.statusCode}'),
        );
      }
      final dir = await getTemporaryDirectory();
      final folder = Directory(p.join(dir.path, 'updates'));
      if (!folder.existsSync()) {
        folder.createSync(recursive: true);
      }
      final fileName = release.apkName.trim().isEmpty ? 'bookkeeping-update.apk' : release.apkName.trim();
      final file = File(p.join(folder.path, fileName));
      final sink = file.openWrite();
      var received = 0;
      final total = response.contentLength ?? (release.apkSize > 0 ? release.apkSize : null);
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.close();
      await AppLog.info('update', '已下载安装包 $fileName');
      return Success(file.path);
    } catch (error, stack) {
      await AppLog.error('update', '下载安装包失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.updateFailed, '下载安装包失败：$error'));
    }
  }

  @override
  Future<Result<void>> installApk(String path) async {
    try {
      await _channel.invokeMethod<void>('installApk', {'path': path});
      return const Success(null);
    } on PlatformException catch (error) {
      await AppLog.warn('update', error.message ?? '无法打开安装界面');
      return Failure(AppFailure(FailureCode.updateFailed, error.message ?? '无法打开安装界面'));
    } catch (error, stack) {
      await AppLog.error('update', '无法打开安装界面', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.updateFailed, '无法打开安装界面：$error'));
    }
  }

  @override
  Future<Result<void>> openUrl(String url) async {
    try {
      await _channel.invokeMethod<void>('openUrl', {'url': url});
      return const Success(null);
    } on PlatformException catch (error) {
      return Failure(AppFailure(FailureCode.updateFailed, error.message ?? '无法打开链接'));
    } catch (error) {
      return Failure(AppFailure(FailureCode.updateFailed, '无法打开链接：$error'));
    }
  }
}
