import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/model_settings_store.dart';

class DeviceModelSettingsStore implements ModelSettingsStore {
  DeviceModelSettingsStore({
    FlutterSecureStorage? secureStorage,
  }) : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const _enabledKey = 'model_enabled';
  static const _baseUrlKey = 'model_base_url';
  static const _modelKey = 'model_name';
  static const _vendorKey = 'model_vendor';
  static const _apiKeyKey = 'model_api_key';

  final FlutterSecureStorage _secureStorage;

  @override
  Future<ModelSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ModelSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      baseUrl: prefs.getString(_baseUrlKey) ?? '',
      apiKey: await _secureStorage.read(key: _apiKeyKey) ?? '',
      model: prefs.getString(_modelKey) ?? '',
      vendorId: prefs.getString(_vendorKey) ?? '',
    );
  }

  @override
  Future<void> save(ModelSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, settings.enabled);
    await prefs.setString(_baseUrlKey, settings.baseUrl.trim());
    await prefs.setString(_modelKey, settings.model.trim());
    await prefs.setString(_vendorKey, settings.vendorId.trim());
    final apiKey = settings.apiKey.trim();
    if (apiKey.isEmpty) {
      await _secureStorage.delete(key: _apiKeyKey);
    } else {
      await _secureStorage.write(key: _apiKeyKey, value: apiKey);
    }
  }
}
