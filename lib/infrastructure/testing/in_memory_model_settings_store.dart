import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/model_settings_store.dart';

class InMemoryModelSettingsStore implements ModelSettingsStore {
  InMemoryModelSettingsStore([this._settings = const ModelSettings.disabled()]);

  ModelSettings _settings;

  @override
  Future<ModelSettings> load() async => _settings;

  @override
  Future<void> save(ModelSettings settings) async {
    _settings = settings;
  }
}
