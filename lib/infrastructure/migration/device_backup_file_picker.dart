import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../domain/migration/ledger_backup.dart';

class DeviceBackupFilePicker implements BackupFilePicker {
  @override
  Future<PickedBackupFile?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }
    final file = result.files.single;
    final bytes = file.bytes ?? await _readPath(file.path);
    if (bytes == null) {
      return null;
    }
    return PickedBackupFile(name: file.name, bytes: bytes);
  }

  Future<Uint8List?> _readPath(String? path) async {
    if (path == null || path.isEmpty) return null;
    return File(path).readAsBytes();
  }
}
