import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../domain/update/entities/app_release.dart';
import '../../domain/update/ports/update_installer.dart';
import 'url_launcher_opener.dart';

/// iOS 和其他不能直接安装 APK 的平台：检查更新后打开发布页。
class ReleasePageUpdateInstaller implements UpdateInstaller {
  ReleasePageUpdateInstaller({UrlLauncherOpener? opener})
      : _opener = opener ?? const UrlLauncherOpener();

  final UrlLauncherOpener _opener;

  static const _message = '请通过发布页更新，不能直接安装安装包';

  @override
  Future<Result<String>> downloadApk(
    AppRelease release, {
    void Function(int received, int? total)? onProgress,
  }) async {
    return const Failure(AppFailure(FailureCode.updateFailed, _message));
  }

  @override
  Future<Result<void>> installApk(String path) async {
    return const Failure(AppFailure(FailureCode.updateFailed, _message));
  }

  @override
  Future<Result<void>> openUrl(String url) => _opener.open(url);
}
