import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CameraCaptureCache {
  static final _cameraFileName = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}.+\.(jpe?g|png|heic|heif)$',
    caseSensitive: false,
  );

  Future<void> deleteIfExists(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> deleteEmptyFiles({Directory? directory}) async {
    final dir = directory ?? await getTemporaryDirectory();
    if (!dir.existsSync()) return;
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      if (!_isJpeg(entity.path)) continue;
      try {
        if (entity.lengthSync() == 0) {
          await entity.delete();
        }
      } catch (_) {}
    }
  }

  Future<void> sweepAbandoned({Directory? directory}) async {
    final dir = directory ?? await getTemporaryDirectory();
    if (!dir.existsSync()) return;
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      if (!_isJpeg(entity.path)) continue;
      try {
        await entity.delete();
      } catch (_) {}
    }
  }

  Future<void> sweepAbandonedCameraFiles({Directory? directory}) async {
    final dir = directory ?? await getTemporaryDirectory();
    if (!dir.existsSync()) return;
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      if (!isCameraCaptureFile(entity.path)) continue;
      try {
        await entity.delete();
      } catch (_) {}
    }
  }

  Future<bool> waitUntilReady(
    String path, {
    Duration timeout = const Duration(seconds: 10),
    Duration interval = const Duration(milliseconds: 50),
  }) async {
    final file = File(path);
    final deadline = DateTime.now().add(timeout);
    while (true) {
      try {
        if (file.existsSync() && file.lengthSync() > 0) return true;
      } catch (_) {}
      if (!DateTime.now().isBefore(deadline)) break;
      await Future<void>.delayed(interval);
    }
    try {
      return file.existsSync() && file.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  static bool isCameraCaptureFile(String path) {
    return _cameraFileName.hasMatch(p.basename(path));
  }

  static bool _isJpeg(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.heic') ||
        lower.endsWith('.heif');
  }
}
