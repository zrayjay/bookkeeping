import '../../../core/result/result.dart';
import '../entities/app_release.dart';

abstract class UpdateInstaller {
  Future<Result<String>> downloadApk(
    AppRelease release, {
    void Function(int received, int? total)? onProgress,
  });

  Future<Result<void>> installApk(String path);

  Future<Result<void>> openUrl(String url);
}
