import '../../../core/result/result.dart';
import '../entities/app_release.dart';

abstract class ReleaseCatalog {
  Future<Result<AppRelease?>> latest();
}
