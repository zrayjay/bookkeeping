import 'package:bookkeeping/domain/capture/entities/model_vendor.dart';
import 'package:bookkeeping/domain/capture/parsers/model_list_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses openai style model list', () {
    const raw = '{"data":[{"id":"gpt-4o-mini"},{"id":"gpt-4o"}]}';
    final result = ModelListParser.parse(raw);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue, ['gpt-4o', 'gpt-4o-mini']);
  });

  test('parses ollama style model list', () {
    const raw = '{"models":[{"name":"qwen2.5"},{"name":"llava"}]}';
    final result = ModelListParser.parse(raw);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue, ['llava', 'qwen2.5']);
  });

  test('matches vendor by saved base url', () {
    final vendor = ModelVendors.match(baseUrl: 'https://api.deepseek.com/v1');
    expect(vendor.id, 'deepseek');
    expect(vendor.name, 'DeepSeek');
  });

  test('matches zhipu coding plan url', () {
    final vendor = ModelVendors.match(baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4');
    expect(vendor.id, 'zhipu_coding');
    expect(vendor.name, '智谱 Coding');
  });

  test('resolved ollama url still follows the platform flag', () {
    final vendor = ModelVendors.byId('ollama');
    expect(ModelVendors.resolvedBaseUrl(vendor, ios: false), 'http://127.0.0.1:11434/v1');
    expect(ModelVendors.resolvedBaseUrl(vendor, ios: true), isEmpty);
  });
}
