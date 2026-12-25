import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/policies/model_endpoint_policy.dart';
import 'package:bookkeeping/domain/platform/app_platform.dart';
import 'package:bookkeeping/infrastructure/settings/platform_aware_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ios load hides android emulator model address', () async {
    final inner = InMemoryModelSettingsStore();
    await inner.save(
      const ModelSettings(
        enabled: true,
        baseUrl: 'http://10.0.2.2:11434/v1',
        apiKey: '',
        model: 'qwen',
        vendorId: 'ollama',
      ),
    );
    final store = PlatformAwareModelSettingsStore(
      inner,
      const ModelEndpointPolicy(AppPlatform.ios),
    );

    final loaded = await store.load();
    expect(loaded.baseUrl, isEmpty);
    expect((await inner.load()).baseUrl, 'http://10.0.2.2:11434/v1');
  });
}
