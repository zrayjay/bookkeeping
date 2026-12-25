import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/policies/model_endpoint_policy.dart';
import '../../domain/capture/ports/model_settings_store.dart';

/// 读取配置时按当前平台改写不可用地址，避免把 Android 模拟器地址带到 iPhone。
class PlatformAwareModelSettingsStore implements ModelSettingsStore {
  PlatformAwareModelSettingsStore(this._inner, this._policy);

  final ModelSettingsStore _inner;
  final ModelEndpointPolicy _policy;

  ModelSettingsStore get persisted => _inner;

  @override
  Future<ModelSettings> load() async {
    return _policy.adaptLoaded(await _inner.load());
  }

  @override
  Future<void> save(ModelSettings settings) => _inner.save(settings);
}
