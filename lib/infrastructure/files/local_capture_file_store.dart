import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/capture/ports/capture_file_store.dart';
import '../../domain/capture/ports/capture_image_normalizer.dart';
import 'device_capture_image_normalizer.dart';

class LocalCaptureFileStore implements CaptureFileStore {
  LocalCaptureFileStore({
    Uuid? uuid,
    CaptureImageNormalizer? normalizer,
  })  : _uuid = uuid ?? const Uuid(),
        _normalizer = normalizer ?? DeviceCaptureImageNormalizer();

  final Uuid _uuid;
  final CaptureImageNormalizer _normalizer;

  Future<void> clearLeftovers() async {
    final dir = await getTemporaryDirectory();
    for (final name in ['captures', 'captures-normalized']) {
      final folder = Directory(p.join(dir.path, name));
      if (folder.existsSync()) {
        await folder.delete(recursive: true);
      }
    }
  }

  @override
  Future<String> persistTempCopy(String sourcePath) async {
    final dir = await getTemporaryDirectory();
    final folder = Directory(p.join(dir.path, 'captures'));
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
    }
    final normalized = await _normalizer.normalize(sourcePath);
    final target = p.join(folder.path, '${_uuid.v4()}${p.extension(normalized)}');
    await File(normalized).copy(target);
    if (normalized != sourcePath) {
      try {
        await File(normalized).delete();
      } catch (_) {}
    }
    return target;
  }

  @override
  Future<void> deleteIfExists(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }
}
