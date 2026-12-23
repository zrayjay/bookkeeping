import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/capture/ports/capture_file_store.dart';

class LocalCaptureFileStore implements CaptureFileStore {
  LocalCaptureFileStore({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  Future<void> clearLeftovers() async {
    final dir = await getTemporaryDirectory();
    final folder = Directory(p.join(dir.path, 'captures'));
    if (folder.existsSync()) {
      await folder.delete(recursive: true);
    }
  }

  @override
  Future<String> persistTempCopy(String sourcePath) async {
    final dir = await getTemporaryDirectory();
    final folder = Directory(p.join(dir.path, 'captures'));
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
    }
    final target = p.join(folder.path, '${_uuid.v4()}${p.extension(sourcePath)}');
    await File(sourcePath).copy(target);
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
