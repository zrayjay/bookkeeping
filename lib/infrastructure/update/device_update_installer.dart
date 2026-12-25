import '../../domain/platform/ports/platform_capabilities.dart';
import '../../domain/update/ports/update_installer.dart';
import '../platform/device_platform_capabilities.dart';
import 'android_apk_update_installer.dart';
import 'release_page_update_installer.dart';

/// 按平台选出更新策略：Android 走 APK 安装，其余平台打开发布页。
class DeviceUpdateInstaller {
  DeviceUpdateInstaller._();

  static UpdateInstaller create({
    PlatformCapabilities capabilities = const DevicePlatformCapabilities(),
  }) {
    if (capabilities.supportsInAppPackageInstall) {
      return AndroidApkUpdateInstaller();
    }
    return ReleasePageUpdateInstaller();
  }
}
