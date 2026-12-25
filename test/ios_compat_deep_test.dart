import 'dart:io';

import 'package:bookkeeping/app/camera_pick_error.dart';
import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/capture/capture_commands.dart';
import 'package:bookkeeping/core/error/app_failure.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/capture_input.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/entities/model_vendor.dart';
import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/policies/model_endpoint_policy.dart';
import 'package:bookkeeping/domain/capture/ports/capture_file_store.dart';
import 'package:bookkeeping/domain/capture/ports/capture_image_normalizer.dart';
import 'package:bookkeeping/domain/capture/ports/text_recognizer.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/migration/migration_endpoint.dart';
import 'package:bookkeeping/domain/platform/app_platform.dart';
import 'package:bookkeeping/domain/platform/ports/platform_capabilities.dart';
import 'package:bookkeeping/features/settings/migration_send_page.dart';
import 'package:bookkeeping/features/settings/model_settings_page.dart';
import 'package:bookkeeping/features/settings/update_page.dart';
import 'package:bookkeeping/infrastructure/files/capture_image_picker.dart';
import 'package:bookkeeping/infrastructure/files/device_capture_image_normalizer.dart';
import 'package:bookkeeping/infrastructure/files/local_capture_file_store.dart';
import 'package:image_picker/image_picker.dart';
import 'package:bookkeeping/infrastructure/migration/lan_backup_transfer.dart';
import 'package:bookkeeping/infrastructure/platform/device_platform_capabilities.dart';
import 'package:bookkeeping/infrastructure/settings/platform_aware_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/update/device_update_installer.dart';
import 'package:bookkeeping/infrastructure/update/release_page_update_installer.dart';
import 'package:bookkeeping/infrastructure/update/url_launcher_opener.dart';
import 'package:bookkeeping/domain/update/entities/app_release.dart';
import 'package:bookkeeping/domain/update/ports/release_catalog.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeNormalizer implements CaptureImageNormalizer {
  _FakeNormalizer(this.outputPath);

  final String outputPath;
  String? lastSource;

  @override
  Future<String> normalize(String sourcePath) async {
    lastSource = sourcePath;
    return outputPath;
  }
}

class _IosCapabilities implements PlatformCapabilities {
  @override
  AppPlatform get platform => AppPlatform.ios;

  @override
  bool get supportsInAppPackageInstall => false;

  @override
  bool get recoversLostPickerData => true;

  @override
  String get ollamaAddressHint =>
      'iPhone 访问不到电脑上的 127.0.0.1。请填写运行 Ollama 的电脑局域网地址，例如 http://192.168.1.8:11434/v1。模拟器可以使用 http://127.0.0.1:11434/v1。';
}

class _FakeCatalog implements ReleaseCatalog {
  _FakeCatalog(this.release);

  final AppRelease? release;

  @override
  Future<Result<AppRelease?>> latest() async => Success(release);
}

class _JpegOnlyFileStore implements CaptureFileStore {
  @override
  Future<String> persistTempCopy(String sourcePath) async => 'normalized.jpg';

  @override
  Future<void> deleteIfExists(String path) async {}
}

class _HeicHostileRecognizer implements TextRecognizer {
  final paths = <String>[];
  var calls = 0;

  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    paths.add(imagePath);
    calls += 1;
    if (imagePath.toLowerCase().endsWith('.heic')) {
      return const Failure(AppFailure(FailureCode.ocrFailed, 'HEIC 无法识别'));
    }
    if (calls == 1) {
      return const Success(RecognizedText(fullText: '看不清', lines: ['看不清']));
    }
    return const Success(
      RecognizedText(
        fullText: '微信支付\n支付成功\n瑞幸咖啡\n¥28.00',
        lines: ['微信支付', '支付成功', '瑞幸咖啡', '¥28.00'],
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ios = ModelEndpointPolicy(AppPlatform.ios);
  const android = ModelEndpointPolicy(AppPlatform.android);

  group('model endpoint policy', () {
    test('accepts lan http, localhost http and public https on ios', () {
      expect(ios.validate('http://192.168.0.12:11434/v1'), isNull);
      expect(ios.validate('http://10.1.2.3:11434/v1'), isNull);
      expect(ios.validate('http://172.16.0.8:11434/v1'), isNull);
      expect(ios.validate('http://172.31.255.1:11434/v1'), isNull);
      expect(ios.validate('http://127.0.0.1:11434/v1'), isNull);
      expect(ios.validate('http://localhost:11434/v1'), isNull);
      expect(ios.validate('http://MacBook.local:11434/v1'), isNull);
      expect(ios.validate('https://api.deepseek.com/v1'), isNull);
    });

    test('rejects public http, android emulator host and malformed urls on ios', () {
      expect(ios.validate('http://example.com/v1'), contains('HTTPS'));
      expect(ios.validate('http://8.8.8.8/v1'), contains('HTTPS'));
      expect(ios.validate('http://172.15.0.1/v1'), contains('HTTPS'));
      expect(ios.validate('http://172.32.0.1/v1'), contains('HTTPS'));
      expect(ios.validate('http://10.0.2.2:11434/v1'), contains('Android'));
      expect(ios.validate('http://192.168.evil.com/v1'), contains('HTTPS'));
      expect(ios.validate('http://10.example.com/v1'), contains('HTTPS'));
      expect(ios.validate('http://192.168.1/v1'), contains('HTTPS'));
      expect(ios.validate('http://[::1]:11434/v1'), isNull);
      expect(ios.validate('ftp://192.168.1.8/v1'), contains('http'));
      expect(ios.validate('192.168.1.8:11434'), contains('http'));
      expect(ios.validate(''), contains('接口地址'));
    });

    test('android still allows public http endpoints', () {
      expect(android.validate('http://example.com/v1'), isNull);
      expect(android.validate('http://10.0.2.2:11434/v1'), isNull);
    });

    test('loaded android emulator url is cleared only on ios', () {
      const settings = ModelSettings(
        enabled: true,
        baseUrl: ' http://10.0.2.2:11434/v1 ',
        apiKey: '',
        model: 'qwen',
        vendorId: 'custom',
      );
      expect(ios.adaptLoaded(settings).baseUrl, isEmpty);
      expect(android.adaptLoaded(settings).baseUrl, 'http://10.0.2.2:11434/v1');
    });

    test('ollama default stays empty on ios and local on android', () {
      final ollama = ModelVendors.byId('ollama');
      expect(ios.defaultBaseUrl(ollama), isEmpty);
      expect(android.defaultBaseUrl(ollama), 'http://127.0.0.1:11434/v1');
      expect(ios.defaultBaseUrl(ModelVendors.byId('deepseek')), 'https://api.deepseek.com/v1');
    });
  });

  group('platform aware settings store', () {
    test('ios load does not persist the rewritten empty url', () async {
      final inner = InMemoryModelSettingsStore();
      await inner.save(
        const ModelSettings(
          enabled: true,
          baseUrl: 'http://10.0.2.2:11434/v1',
          apiKey: '',
          model: 'qwen',
          vendorId: 'ollama',
        ),
      );
      final store = PlatformAwareModelSettingsStore(inner, ios);
      expect((await store.load()).baseUrl, isEmpty);
      expect((await inner.load()).baseUrl, 'http://10.0.2.2:11434/v1');
    });
  });

  group('image normalize and persist', () {
    const channel = MethodChannel('bookkeeping/image');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('bk-compat-');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (call) async {
        if (call.method == 'getTemporaryDirectory') {
          return tempDir.path;
        }
        return null;
      });
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, null);
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('jpeg png skip conversion, heic webp and extensionless files convert', () async {
      final converted = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'convertToJpeg');
        final args = Map<String, Object?>.from(call.arguments as Map);
        final target = args['target']! as String;
        await File(target).writeAsBytes(const [0xFF, 0xD8, 0xFF, 0xD9]);
        converted.add(args['path']! as String);
        return target;
      });

      final normalizer = DeviceCaptureImageNormalizer();
      expect(await normalizer.normalize('/tmp/a.JPG'), '/tmp/a.JPG');
      expect(await normalizer.normalize('/tmp/a.png'), '/tmp/a.png');

      final heic = p.join(tempDir.path, 'shot.heic');
      final webp = p.join(tempDir.path, 'shot.webp');
      final bare = p.join(tempDir.path, 'shot');
      await File(heic).writeAsBytes(const [1, 2, 3]);
      await File(webp).writeAsBytes(const [1, 2, 3]);
      await File(bare).writeAsBytes(const [1, 2, 3]);

      expect(p.extension(await normalizer.normalize(heic)).toLowerCase(), '.jpg');
      expect(p.extension(await normalizer.normalize(webp)).toLowerCase(), '.jpg');
      expect(p.extension(await normalizer.normalize(bare)).toLowerCase(), '.jpg');
      expect(converted, [heic, webp, bare]);
    });

    test('native conversion returning a missing file falls back to original', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => '/tmp/missing-converted.jpg');
      final heic = p.join(tempDir.path, 'shot.heif');
      await File(heic).writeAsBytes(const [1, 2, 3]);
      expect(await DeviceCaptureImageNormalizer().normalize(heic), heic);
    });

    test('persistTempCopy stores the normalized jpeg and deletes the intermediate file', () async {
      final source = p.join(tempDir.path, 'origin.heic');
      final jpeg = p.join(tempDir.path, 'converted.jpg');
      await File(source).writeAsBytes(const [9, 9, 9]);
      await File(jpeg).writeAsBytes(const [0xFF, 0xD8, 0xFF, 0xD9]);
      final store = LocalCaptureFileStore(normalizer: _FakeNormalizer(jpeg));

      final persisted = await store.persistTempCopy(source);
      expect(p.extension(persisted).toLowerCase(), '.jpg');
      expect(File(persisted).readAsBytesSync(), [0xFF, 0xD8, 0xFF, 0xD9]);
      expect(File(jpeg).existsSync(), isFalse);
      expect(File(source).existsSync(), isTrue);
    });

    test('clearLeftovers removes capture copies and leftover normalized files', () async {
      final captures = Directory(p.join(tempDir.path, 'captures'))..createSync();
      final normalized = Directory(p.join(tempDir.path, 'captures-normalized'))..createSync();
      File(p.join(captures.path, 'a.jpg')).writeAsBytesSync(const [1]);
      File(p.join(normalized.path, 'b.jpg')).writeAsBytesSync(const [1]);

      await LocalCaptureFileStore().clearLeftovers();
      expect(captures.existsSync(), isFalse);
      expect(normalized.existsSync(), isFalse);
    });
  });

  group('update strategy', () {
    test('ios factory uses release page installer and refuses apk actions', () async {
      final installer = DeviceUpdateInstaller.create(capabilities: _IosCapabilities());
      expect(installer, isA<ReleasePageUpdateInstaller>());
      const release = AppRelease(
        tagName: 'v1.1.0',
        version: '1.1.0',
        name: '1.1.0',
        notes: '',
        htmlUrl: 'https://example.com',
        apkUrl: 'https://example.com/a.apk',
      );
      expect((await installer.downloadApk(release)).failure.message, contains('发布页'));
      expect((await installer.installApk('/tmp/a.apk')).failure.message, contains('发布页'));
    });

    test('url opener rejects non-http schemes before launching', () async {
      final result = await const UrlLauncherOpener().open('javascript:alert(1)');
      expect(result.isFailure, isTrue);
    });

    test('ios url opener does not fall back to the android openUrl channel', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const channel = MethodChannel('bookkeeping/update');
      var androidCalled = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        androidCalled = true;
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final result = await const UrlLauncherOpener().open('https://example.com/release');
      expect(androidCalled, isFalse);
      expect(result.isFailure, isTrue);
    });

    test('android url opener can fall back to the native openUrl channel', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const channel = MethodChannel('bookkeeping/update');
      var androidCalled = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'openUrl');
        androidCalled = true;
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final result = await const UrlLauncherOpener().open('https://example.com/release');
      expect(androidCalled, isTrue);
      expect(result.isSuccess, isTrue);
    });

    testWidgets('ios update page offers release page when a newer apk exists', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            platformCapabilitiesProvider.overrideWithValue(_IosCapabilities()),
            releaseCatalogProvider.overrideWithValue(
              _FakeCatalog(
                const AppRelease(
                  tagName: 'v1.2.0',
                  version: '1.2.0',
                  name: '1.2.0',
                  notes: '修兼容',
                  htmlUrl: 'https://example.com/release',
                  apkName: 'bookkeeping.apk',
                  apkUrl: 'https://example.com/bookkeeping.apk',
                ),
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const UpdatePage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('发现新版本 1.2.0，请打开发布页更新'), findsOneWidget);
      expect(find.text('打开发布页'), findsOneWidget);
      expect(find.text('下载并安装'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('capture fallback', () {
    test('failed parse retries ocr on the normalized jpeg instead of the original heic', () async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      final recognizer = _HeicHostileRecognizer();
      final ingest = IngestCapture(
        repository: repo,
        recognizer: recognizer,
        fileStore: _JpegOnlyFileStore(),
        clock: FixedClock(DateTime(2026, 12, 25, 11)),
      );

      final result = await ingest.call(
        CaptureInput(
          sourceType: CaptureSourceType.gallery,
          imagePath: 'photo.heic',
          capturedAt: DateTime(2026, 12, 25, 11),
          fingerprint: 'heic-fallback',
        ),
      );

      expect(recognizer.paths, ['normalized.jpg', 'normalized.jpg']);
      expect(result.isSuccess, isTrue);
      expect(result.requireValue.draft?.amount.fen, 2800);
    });
  });

  group('migration and permissions', () {
    test('lan download failure tells users about local network and file fallback', () async {
      final result = await const LanBackupClient().download(
        const MigrationEndpoint(host: '127.0.0.1', port: 1, token: 'abcd'),
      );
      expect(result.isFailure, isTrue);
      expect(result.failure.message, contains('本地网络'));
      expect(result.failure.message, contains('备份文件'));
    });

    test('missing camera is reported before the system picker opens', () async {
      const channel = MethodChannel('bookkeeping/image');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'isCameraAvailable');
        return false;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      expect(await captureCameraAvailable(channel: channel), isFalse);
      try {
        await pickCapturePhoto(ImagePicker(), channel: channel);
        fail('expected missing camera');
      } on PlatformException catch (error) {
        expect(error.code, 'no_available_camera');
        expect(cameraPickErrorMessage(error), '这台设备没有可用相机');
      }
    });

    test('maps restricted camera and gallery errors', () {
      expect(
        cameraPickErrorMessage(PlatformException(code: 'camera_access_restricted')),
        '需要相机权限才能拍照识别',
      );
      expect(
        cameraPickErrorMessage(PlatformException(code: 'photo_access_restricted'), gallery: true),
        '需要相册权限才能选择截图',
      );
      expect(
        cameraPickErrorMessage(PlatformException(code: 'no_available_camera')),
        '这台设备没有可用相机',
      );
    });

    test('device capabilities follow the current target platform', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const capabilities = DevicePlatformCapabilities();
      expect(capabilities.platform, AppPlatform.ios);
      expect(capabilities.supportsInAppPackageInstall, isFalse);
      expect(capabilities.recoversLostPickerData, isTrue);
      expect(capabilities.ollamaAddressHint, contains('局域网'));
    });
  });

  group('settings and migration widgets', () {
    testWidgets('ios model settings page shows lan ollama hint', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            platformCapabilitiesProvider.overrideWithValue(_IosCapabilities()),
            modelSettingsStoreProvider.overrideWithValue(
              InMemoryModelSettingsStore(
                const ModelSettings(
                  enabled: false,
                  baseUrl: '',
                  apiKey: '',
                  model: '',
                  vendorId: 'ollama',
                ),
              ),
            ),
            modelCatalogCacheProvider.overrideWithValue(InMemoryModelCatalogCache()),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const ModelSettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('局域网地址'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('send page keeps retry after returning from background', (tester) async {
      final repo = InMemoryLedgerRepository();
      await repo.ensureSeeded();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ledgerRepositoryProvider.overrideWithValue(repo),
            budgetStoreProvider.overrideWithValue(InMemoryBudgetStore()),
            modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
            clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 25, 11))),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const MigrationSendPage()),
        ),
      );
      await _waitForSendPage(tester);
      expect(find.text('改用文件发送'), findsOneWidget);

      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.textContaining('刚才离开了前台'), findsNothing);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.textContaining('刚才离开了前台'), findsOneWidget);
      expect(find.text('重新发送'), findsOneWidget);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.textContaining('刚才离开了前台'), findsOneWidget);
      expect(find.text('重新发送'), findsOneWidget);
    });
  });
}

Future<void> _waitForSendPage(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    final ready = find.textContaining('正在等待另一台手机扫码').evaluate().isNotEmpty ||
        find.text('重试').evaluate().isNotEmpty ||
        find.textContaining('同一个 Wi-Fi').evaluate().isNotEmpty;
    if (ready) return;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  }
}
