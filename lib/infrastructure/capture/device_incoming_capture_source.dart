import 'package:flutter/services.dart';

import '../../domain/capture/ports/incoming_capture_source.dart';

class DeviceIncomingCaptureSource implements IncomingCaptureSource {
  static const _channel = MethodChannel('bookkeeping/share');

  @override
  Future<List<String>> takeSharedImagePaths() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('takeSharedImages');
      if (raw == null) return const [];
      return raw.map((item) => '$item').where((item) => item.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<String?> takePasteboardImagePath() async {
    try {
      return await _channel.invokeMethod<String>('takePasteboardImage');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> latestRecentScreenshotPath({
    Duration maxAge = const Duration(minutes: 15),
  }) async {
    try {
      return await _channel.invokeMethod<String>(
        'latestRecentImage',
        {'maxAgeMs': maxAge.inMilliseconds},
      );
    } catch (_) {
      return null;
    }
  }
}
