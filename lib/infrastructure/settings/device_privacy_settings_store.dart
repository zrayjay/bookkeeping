import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/settings/ports/privacy_settings_store.dart';

class DevicePrivacySettingsStore implements PrivacySettingsStore {
  static const _key = 'privacy_amounts_hidden_v1';

  @override
  Future<bool> loadHidden() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  @override
  Future<void> saveHidden(bool hidden) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, hidden);
  }
}
