import 'dart:io';

import 'package:bookkeeping/infrastructure/files/device_capture_image_normalizer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('bookkeeping/image');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('jpeg files skip native conversion', () async {
    var called = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      called = true;
      return null;
    });
    final path = '${Directory.systemTemp.path}/shot.jpg';
    expect(await DeviceCaptureImageNormalizer().normalize(path), path);
    expect(called, isFalse);
  });

  test('heic conversion falls back to the original file when native fails', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'convert_failed');
    });
    final path = '${Directory.systemTemp.path}/shot.heic';
    expect(await DeviceCaptureImageNormalizer().normalize(path), path);
  });
}
