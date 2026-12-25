import 'package:flutter/foundation.dart';

import '../../domain/platform/app_platform.dart';
import '../../domain/platform/ports/platform_capabilities.dart';

class DevicePlatformCapabilities implements PlatformCapabilities {
  const DevicePlatformCapabilities();

  @override
  AppPlatform get platform {
    if (kIsWeb) return AppPlatform.other;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AppPlatform.android;
      case TargetPlatform.iOS:
        return AppPlatform.ios;
      default:
        return AppPlatform.other;
    }
  }

  @override
  bool get supportsInAppPackageInstall => platform.isAndroid;

  @override
  bool get recoversLostPickerData => platform.isAndroid || platform.isIOS;

  @override
  String get ollamaAddressHint {
    if (platform.isIOS) {
      return 'iPhone 访问不到电脑上的 127.0.0.1。请填写运行 Ollama 的电脑局域网地址，例如 http://192.168.1.8:11434/v1。模拟器可以使用 http://127.0.0.1:11434/v1。';
    }
    return '默认连接本机 Ollama。如果服务在另一台电脑上，请改成那台电脑的地址。';
  }
}
