import '../app_platform.dart';

/// 当前运行平台能做什么。界面和应用层只依赖这份能力说明，不直接判断系统。
abstract class PlatformCapabilities {
  AppPlatform get platform;

  /// Android 可以下载 APK 后拉起系统安装；iOS 只能打开发布页。
  bool get supportsInAppPackageInstall;

  /// 选图过程中进程被系统回收后，Android / iOS 都可能找回未处理的图片。
  bool get recoversLostPickerData;

  String get ollamaAddressHint;
}
