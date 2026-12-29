import '../../domain/migration/auto_backup.dart';

class InMemoryAutoBackupStore implements AutoBackupStore {
  AutoBackupSettings _settings = const AutoBackupSettings();

  @override
  Future<AutoBackupSettings> load() async => _settings;

  @override
  Future<void> save(AutoBackupSettings settings) async {
    _settings = settings;
  }
}
