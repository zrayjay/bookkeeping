import '../../platform/app_platform.dart';
import '../policies/model_endpoint_policy.dart';

class ModelVendor {
  const ModelVendor({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKeyRequired = true,
  });

  final String id;
  final String name;
  final String baseUrl;
  final bool apiKeyRequired;
}

class ModelVendors {
  static const customId = 'custom';

  static const all = <ModelVendor>[
    ModelVendor(id: 'openai', name: 'OpenAI', baseUrl: 'https://api.openai.com/v1'),
    ModelVendor(id: 'deepseek', name: 'DeepSeek', baseUrl: 'https://api.deepseek.com/v1'),
    ModelVendor(
      id: 'dashscope',
      name: '通义千问',
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    ),
    ModelVendor(id: 'moonshot', name: '月之暗面', baseUrl: 'https://api.moonshot.cn/v1'),
    ModelVendor(id: 'zhipu', name: '智谱 GLM', baseUrl: 'https://open.bigmodel.cn/api/paas/v4'),
    ModelVendor(
      id: 'zhipu_coding',
      name: '智谱 Coding',
      baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
    ),
    ModelVendor(id: 'siliconflow', name: '硅基流动', baseUrl: 'https://api.siliconflow.cn/v1'),
    ModelVendor(
      id: 'doubao',
      name: '豆包',
      baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
    ),
    ModelVendor(
      id: 'hunyuan',
      name: '腾讯混元',
      baseUrl: 'https://api.hunyuan.cloud.tencent.com/v1',
    ),
    ModelVendor(id: 'yi', name: '零一万物', baseUrl: 'https://api.lingyiwanwu.com/v1'),
    ModelVendor(id: 'minimax', name: 'MiniMax', baseUrl: 'https://api.minimax.chat/v1'),
    ModelVendor(id: 'groq', name: 'Groq', baseUrl: 'https://api.groq.com/openai/v1'),
    ModelVendor(id: 'openrouter', name: 'OpenRouter', baseUrl: 'https://openrouter.ai/api/v1'),
    ModelVendor(
      id: 'ollama',
      name: 'Ollama',
      baseUrl: 'http://127.0.0.1:11434/v1',
      apiKeyRequired: false,
    ),
    ModelVendor(id: customId, name: '自定义', baseUrl: ''),
  ];

  static String resolvedBaseUrl(ModelVendor vendor, {required bool ios}) {
    return ModelEndpointPolicy(ios ? AppPlatform.ios : AppPlatform.android).defaultBaseUrl(vendor);
  }

  static ModelVendor byId(String id) {
    return all.firstWhere((item) => item.id == id, orElse: () => all.last);
  }

  static ModelVendor match({String vendorId = '', String baseUrl = ''}) {
    if (vendorId.trim().isNotEmpty) {
      return byId(vendorId.trim());
    }
    final url = _normalize(baseUrl);
    if (url.isEmpty) {
      return all.first;
    }
    for (final vendor in all) {
      if (vendor.id == customId) {
        continue;
      }
      if (_normalize(vendor.baseUrl) == url) {
        return vendor;
      }
    }
    return byId(customId);
  }

  static String _normalize(String url) {
    var value = url.trim();
    if (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
}
