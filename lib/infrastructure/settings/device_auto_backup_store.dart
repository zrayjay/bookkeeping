import 'package:shared_preferences/shared_preferences.dart';

import '../../core/time/local_time.dart';
import '../../domain/migration/auto_backup.dart';

class DeviceAutoBackupStore implements AutoBackupStore {
  static const _enabledKey = 'auto_backup_enabled';
  static const _intervalKey = 'auto_backup_interval_days';
  static const _lastKey = 'auto_backup_last_at';
  static const _keepKey = 'auto_backup_keep_count';

  @override
  Future<AutoBackupSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final lastRaw = prefs.getString(_lastKey);
    return AutoBackupSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      intervalDays: prefs.getInt(_intervalKey) ?? 7,
      lastBackupAt: lastRaw == null ? null : parseLocalTime(lastRaw),
      keepCount: prefs.getInt(_keepKey) ?? 5,
    );
  }

  @override
  Future<void> save(AutoBackupSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, settings.enabled);
    await prefs.setInt(_intervalKey, settings.intervalDays);
    await prefs.setInt(_keepKey, settings.keepCount);
    if (settings.lastBackupAt == null) {
      await prefs.remove(_lastKey);
    } else {
      await prefs.setString(_lastKey, storeLocalTime(settings.lastBackupAt!));
    }
  }
}
