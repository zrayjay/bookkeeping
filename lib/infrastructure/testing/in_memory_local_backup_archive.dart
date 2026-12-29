import '../../domain/migration/auto_backup.dart';

class InMemoryLocalBackupArchive implements LocalBackupArchive {
  final Map<String, List<int>> _files = {};
  final Map<String, DateTime> _created = {};

  @override
  Future<LocalBackupFile> write({
    required String fileName,
    required List<int> bytes,
    required DateTime createdAt,
  }) async {
    _files[fileName] = List.of(bytes);
    _created[fileName] = createdAt;
    return LocalBackupFile(
      path: fileName,
      fileName: fileName,
      createdAt: createdAt,
      bytes: bytes.length,
    );
  }

  @override
  Future<List<LocalBackupFile>> list() async {
    final names = _files.keys.toList()
      ..sort((a, b) => _created[b]!.compareTo(_created[a]!));
    return [
      for (final name in names)
        LocalBackupFile(
          path: name,
          fileName: name,
          createdAt: _created[name]!,
          bytes: _files[name]!.length,
        ),
    ];
  }

  @override
  Future<List<int>> read(String path) async {
    final bytes = _files[path];
    if (bytes == null) {
      throw StateError('备份不存在');
    }
    return List.of(bytes);
  }

  @override
  Future<void> prune({required int keepCount}) async {
    final files = await list();
    for (final file in files.skip(keepCount)) {
      _files.remove(file.path);
      _created.remove(file.path);
    }
  }
}
