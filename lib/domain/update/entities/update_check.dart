import '../../../core/app_version.dart';
import 'app_release.dart';

class UpdateCheck {
  const UpdateCheck({
    required this.currentVersion,
    this.release,
  });

  final String currentVersion;
  final AppRelease? release;

  bool get hasRelease => release != null;

  bool get hasUpdate => release != null && AppVersion.isNewer(release!.version, currentVersion);
}
