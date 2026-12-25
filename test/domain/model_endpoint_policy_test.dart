import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/entities/model_vendor.dart';
import 'package:bookkeeping/domain/capture/policies/model_endpoint_policy.dart';
import 'package:bookkeeping/domain/platform/app_platform.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const android = ModelEndpointPolicy(AppPlatform.android);
  const ios = ModelEndpointPolicy(AppPlatform.ios);
  final ollama = ModelVendors.byId('ollama');

  test('android keeps the local ollama address', () {
    expect(android.defaultBaseUrl(ollama), 'http://127.0.0.1:11434/v1');
  });

  test('ios leaves ollama url empty so users fill in a lan address', () {
    expect(ios.defaultBaseUrl(ollama), isEmpty);
  });

  test('ios clears android emulator host when loading saved settings', () {
    const settings = ModelSettings(
      enabled: true,
      baseUrl: 'http://10.0.2.2:11434/v1',
      apiKey: '',
      model: 'qwen',
      vendorId: 'ollama',
    );
    expect(ios.adaptLoaded(settings).baseUrl, isEmpty);
    expect(android.adaptLoaded(settings).baseUrl, 'http://10.0.2.2:11434/v1');
  });

  test('ios rejects public http endpoints and accepts lan http', () {
    expect(ios.validate('http://example.com/v1'), contains('HTTPS'));
    expect(ios.validate('http://192.168.1.8:11434/v1'), isNull);
    expect(ios.validate('https://api.deepseek.com/v1'), isNull);
    expect(android.validate('http://example.com/v1'), isNull);
  });
}
