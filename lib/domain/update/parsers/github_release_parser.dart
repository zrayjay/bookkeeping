import 'dart:convert';

import '../../../core/app_version.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/result/result.dart';
import '../entities/app_release.dart';

class GithubReleaseParser {
  static Result<AppRelease> parse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const Failure(AppFailure(FailureCode.updateFailed, 'Release 数据格式不正确'));
      }
      if (decoded['draft'] == true) {
        return const Failure(AppFailure(FailureCode.updateFailed, '最新 Release 还是草稿，暂不可用'));
      }
      final tag = decoded['tag_name']?.toString().trim() ?? '';
      if (tag.isEmpty) {
        return const Failure(AppFailure(FailureCode.updateFailed, 'Release 缺少版本号'));
      }
      final assets = decoded['assets'];
      Map<dynamic, dynamic>? apk;
      if (assets is List) {
        for (final item in assets) {
          if (item is! Map) continue;
          final name = item['name']?.toString() ?? '';
          if (name.toLowerCase().endsWith('.apk')) {
            apk = item;
            break;
          }
        }
      }
      return Success(
        AppRelease(
          tagName: tag,
          version: AppVersion.normalize(tag),
          name: decoded['name']?.toString().trim().isNotEmpty == true
              ? decoded['name'].toString().trim()
              : tag,
          notes: decoded['body']?.toString().trim() ?? '',
          htmlUrl: decoded['html_url']?.toString() ?? '',
          apkName: apk?['name']?.toString() ?? '',
          apkUrl: apk?['browser_download_url']?.toString() ?? '',
          apkSize: apk?['size'] is int ? apk!['size'] as int : int.tryParse('${apk?['size'] ?? ''}') ?? 0,
          publishedAt: DateTime.tryParse(decoded['published_at']?.toString() ?? ''),
        ),
      );
    } catch (_) {
      return const Failure(AppFailure(FailureCode.updateFailed, 'Release 数据解析失败'));
    }
  }
}
