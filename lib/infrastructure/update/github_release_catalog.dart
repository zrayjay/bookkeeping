import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/app_version.dart';
import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/update/entities/app_release.dart';
import '../../domain/update/parsers/github_release_parser.dart';
import '../../domain/update/ports/release_catalog.dart';

class GithubReleaseCatalog implements ReleaseCatalog {
  GithubReleaseCatalog({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<Result<AppRelease?>> latest() async {
    final uri = Uri.parse(
      'https://api.github.com/repos/${AppVersion.githubOwner}/${AppVersion.githubRepo}/releases/latest',
    );
    try {
      final response = await _client
          .get(
            uri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'bookkeeping-app',
              'X-GitHub-Api-Version': '2022-11-28',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 404) {
        await AppLog.info('update', '没有找到可用的 GitHub Release');
        return const Success(null);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await AppLog.warn('update', '检查更新失败，接口返回 ${response.statusCode}');
        return Failure(
          AppFailure(FailureCode.updateFailed, '检查更新失败，接口返回 ${response.statusCode}'),
        );
      }
      final parsed = GithubReleaseParser.parse(utf8.decode(response.bodyBytes));
      if (parsed.isFailure) {
        await AppLog.warn('update', parsed.failure.message);
        return Failure(parsed.failure);
      }
      await AppLog.info('update', '获取到最新 Release ${parsed.requireValue.tagName}');
      return Success(parsed.requireValue);
    } on TimeoutException {
      await AppLog.warn('update', '检查更新超时');
      return const Failure(AppFailure(FailureCode.updateFailed, '检查更新超时，请检查网络后重试'));
    } catch (error, stack) {
      await AppLog.error('update', '检查更新失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.updateFailed, '检查更新失败：$error'));
    }
  }
}
