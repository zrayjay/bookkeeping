import '../entities/model_settings.dart';

abstract class ModelSettingsStore {
  Future<ModelSettings> load();
  Future<void> save(ModelSettings settings);
}
