import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/logging/app_log.dart';
import '../../domain/capture/ports/capture_image_normalizer.dart';

/// 识别前把 HEIC 等格式转成 JPEG。转换失败时退回原图，让 OCR 再试一次。
class DeviceCaptureImageNormalizer implements CaptureImageNormalizer {
  DeviceCaptureImageNormalizer({
    MethodChannel? channel,
    Uuid? uuid,
  })  : _channel = channel ?? const MethodChannel('bookkeeping/image'),
        _uuid = uuid ?? const Uuid();

  static const _readyExtensions = {'.jpg', '.jpeg', '.png'};

  final MethodChannel _channel;
  final Uuid _uuid;

  @override
  Future<String> normalize(String sourcePath) async {
    final ext = p.extension(sourcePath).toLowerCase();
    if (_readyExtensions.contains(ext)) {
      return sourcePath;
    }
    String? target;
    try {
      final dir = await getTemporaryDirectory();
      final folder = Directory(p.join(dir.path, 'captures-normalized'));
      if (!folder.existsSync()) {
        folder.createSync(recursive: true);
      }
      target = p.join(folder.path, '${_uuid.v4()}.jpg');
      final converted = await _channel.invokeMethod<String>('convertToJpeg', {
        'path': sourcePath,
        'target': target,
        'quality': 92,
      });
      if (converted != null && converted.isNotEmpty && File(converted).existsSync()) {
        return converted;
      }
    } catch (error, stack) {
      await AppLog.warn('capture', '图片转 JPEG 失败，改用原图识别', detail: '$error\n$stack');
    }
    if (target != null) {
      try {
        final leftover = File(target);
        if (leftover.existsSync()) {
          await leftover.delete();
        }
      } catch (_) {}
    }
    return sourcePath;
  }
}
