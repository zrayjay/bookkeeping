import '../../core/app_version.dart';
import '../../core/result/result.dart';
import '../../domain/update/entities/app_release.dart';
import '../../domain/update/entities/update_check.dart';
import '../../domain/update/ports/release_catalog.dart';
import '../../domain/update/ports/update_installer.dart';

class CheckAppUpdate {
  CheckAppUpdate(this._catalog);

  final ReleaseCatalog _catalog;

  Future<Result<UpdateCheck>> call() async {
    final latest = await _catalog.latest();
    if (latest.isFailure) {
      return Failure(latest.failure);
    }
    return Success(
      UpdateCheck(
        currentVersion: AppVersion.current,
        release: latest.requireValue,
      ),
    );
  }
}

class DownloadAppUpdate {
  DownloadAppUpdate(this._installer);

  final UpdateInstaller _installer;

  Future<Result<String>> call(
    AppRelease release, {
    void Function(int received, int? total)? onProgress,
  }) {
    return _installer.downloadApk(release, onProgress: onProgress);
  }
}

class InstallAppUpdate {
  InstallAppUpdate(this._installer);

  final UpdateInstaller _installer;

  Future<Result<void>> call(String path) => _installer.installApk(path);
}
