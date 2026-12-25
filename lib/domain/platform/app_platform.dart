enum AppPlatform { android, ios, other }

extension AppPlatformX on AppPlatform {
  bool get isAndroid => this == AppPlatform.android;
  bool get isIOS => this == AppPlatform.ios;
}
