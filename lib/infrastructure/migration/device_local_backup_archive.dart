import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/migration/auto_backup.dart';

class DeviceLocalBackupArchive implements LocalBackupArchive {
  Future<Directory> _folder() async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'backups'));
    if (!folder.existsSync()) {
      await folder.create(recursive: true);
    }
    return folder;
  }

  @override
  Future<LocalBackupFile> write({
    required String fileName,
    required List<int> bytes,
    required DateTime createdAt,
  }) async {
    final folder = await _folder();
    final file = File(p.join(folder.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return LocalBackupFile(
      path: file.path,
      fileName: fileName,
      createdAt: createdAt,
      bytes: bytes.length,
    );
  }

  @override
  Future<List<LocalBackupFile>> list() async {
    final folder = await _folder();
    final files = folder
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return [
      for (final file in files)
        LocalBackupFile(
          path: file.path,
          fileName: p.basename(file.path),
          createdAt: file.statSync().modified,
          bytes: file.lengthSync(),
        ),
    ];
  }

  @override
  Future<List<int>> read(String path) async {
    return File(path).readAsBytes();
  }

  @override
  Future<void> prune({required int keepCount}) async {
    final files = await list();
    if (files.length <= keepCount) return;
    for (final file in files.skip(keepCount)) {
      final target = File(file.path);
      if (target.existsSync()) {
        await target.delete();
      }
    }
  }
}
