import 'package:bookkeeping/domain/platform/app_platform.dart';
import 'package:bookkeeping/domain/platform/ports/platform_capabilities.dart';
import 'package:bookkeeping/domain/update/entities/app_release.dart';
import 'package:bookkeeping/infrastructure/update/device_update_installer.dart';
import 'package:bookkeeping/infrastructure/update/release_page_update_installer.dart';
import 'package:flutter_test/flutter_test.dart';

class _IosCapabilities implements PlatformCapabilities {
  @override
  AppPlatform get platform => AppPlatform.ios;

  @override
  bool get supportsInAppPackageInstall => false;

  @override
  bool get recoversLostPickerData => true;

  @override
  String get ollamaAddressHint => '';
}

void main() {
  const release = AppRelease(
    tagName: 'v1.1.0',
    version: '1.1.0',
    name: '1.1.0',
    notes: '',
    htmlUrl: 'https://example.com/release',
    apkName: 'bookkeeping.apk',
    apkUrl: 'https://example.com/bookkeeping.apk',
  );

  test('ios update strategy refuses apk download and install', () async {
    final installer = DeviceUpdateInstaller.create(capabilities: _IosCapabilities());
    expect(installer, isA<ReleasePageUpdateInstaller>());
    expect((await installer.downloadApk(release)).isFailure, isTrue);
    expect((await installer.installApk('/tmp/app.apk')).isFailure, isTrue);
  });
}
