import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/capture/entities/parsed_bill.dart';
import '../../domain/capture/entities/recognized_text.dart';
import '../../domain/capture/parsers/model_bill_mapper.dart';
import '../../domain/capture/ports/bill_model_recognizer.dart';
import '../../domain/capture/ports/model_settings_store.dart';

class OpenAiCompatibleBillRecognizer implements BillModelRecognizer {
  OpenAiCompatibleBillRecognizer(
    this._settingsStore, {
    http.Client? client,
  }) : _client = client ?? http.Client();

  final ModelSettingsStore _settingsStore;
  final http.Client _client;

  static const _systemPrompt = '''
你是记账助手。根据支付截图和可选的 OCR 文本，提取这一笔账。
只返回一个 JSON 对象，不要解释，不要 Markdown。
字段：
- type: expense / income / refund / transfer
- amountYuan: 实际支付或到账金额，正数，最多两位小数
- merchant: 商户或对方名称，不要填栏目标题
- occurredAt: ISO 时间，例如 2026-12-21T11:02:09；看不出就留空
- channel: 微信 / 支付宝 / 云闪付 / 其他
- categoryHint: 餐饮 / 交通 / 日用 / 购物 / 居住 / 医疗 / 娱乐 / 其他 / 工资 / 其他收入
- needsReview: 金额或商户不确定时为 true
- reason: 需要确认时的简短原因
忽略原价、优惠、积分、余额、订单号。支付失败不要编造成功账单。
''';

  @override
  Future<Result<ParsedBill>> recognize({
    required String imagePath,
    required DateTime fallbackTime,
    RecognizedText? ocrText,
  }) async {
    final settings = await _settingsStore.load();
    if (!settings.isReady) {
      return const Failure(AppFailure(FailureCode.modelFailed, '还没有配置可用的模型'));
    }

    try {
      final imageBytes = await File(imagePath).readAsBytes();
      final multimodal = await _complete(
        settingsBaseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
        model: settings.model,
        userContent: [
          {
            'type': 'text',
            'text': _userPrompt(ocrText),
          },
          {
            'type': 'image_url',
            'image_url': {
              'url': 'data:${_mimeType(imagePath)};base64,${base64Encode(imageBytes)}',
            },
          },
        ],
      );
      if (multimodal is Success<String>) {
        final parsed = ModelBillMapper.parse(multimodal.value, fallbackTime);
        if (parsed is Success<ParsedBill>) {
          return parsed;
        }
        if (ocrText == null || ocrText.fullText.trim().isEmpty) {
          return parsed;
        }
      }

      if (ocrText == null || ocrText.fullText.trim().isEmpty) {
        return multimodal is Failure<String>
            ? Failure(multimodal.failure)
            : const Failure(AppFailure(FailureCode.modelFailed, '模型没有返回可用的账单结果'));
      }

      final textOnly = await _complete(
        settingsBaseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
        model: settings.model,
        userContent: _userPrompt(ocrText),
      );
      if (textOnly is Success<String>) {
        return ModelBillMapper.parse(textOnly.value, fallbackTime);
      }
      return Failure(multimodal is Failure<String> ? multimodal.failure : textOnly.failure);
    } on AppFailure catch (failure) {
      await AppLog.warn('model', failure.message);
      return Failure(failure);
    } catch (error, stack) {
      await AppLog.error('model', '模型识别失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.modelFailed, '模型识别失败：$error'));
    }
  }

  Future<Result<String>> _complete({
    required String settingsBaseUrl,
    required String apiKey,
    required String model,
    required Object userContent,
  }) async {
    final uri = Uri.parse(_completionsUrl(settingsBaseUrl));
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}',
    };
    final response = await _client
        .post(
          uri,
          headers: headers,
          body: jsonEncode({
            'model': model.trim(),
            'temperature': 0,
            'messages': [
              {'role': 'system', 'content': _systemPrompt},
              {'role': 'user', 'content': userContent},
            ],
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      await AppLog.warn('model', '模型接口返回 ${response.statusCode}');
      return Failure(
        AppFailure(
          FailureCode.modelFailed,
          '模型接口返回 ${response.statusCode}',
        ),
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      return const Failure(AppFailure(FailureCode.modelFailed, '模型接口返回格式不正确'));
    }
    final content = _readContent(decoded['choices']);
    if (content.trim().isEmpty) {
      return const Failure(AppFailure(FailureCode.modelFailed, '模型没有返回识别结果'));
    }
    return Success(content);
  }

  String _userPrompt(RecognizedText? ocrText) {
    final ocr = ocrText?.fullText.trim() ?? '';
    if (ocr.isEmpty) {
      return '请识别这张支付或账单截图，并按约定返回 JSON。';
    }
    return '请识别这张支付或账单截图，并按约定返回 JSON。\n下面是本地 OCR 文本，仅供参考：\n$ocr';
  }

  String _completionsUrl(String baseUrl) {
    var url = baseUrl.trim();
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.endsWith('/chat/completions')) {
      return url;
    }
    return '$url/chat/completions';
  }

  String _mimeType(String imagePath) {
    switch (p.extension(imagePath).toLowerCase()) {
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }

  String _readContent(Object? choices) {
    if (choices is! List || choices.isEmpty) {
      return '';
    }
    final first = choices.first;
    if (first is! Map) {
      return '';
    }
    final message = first['message'];
    if (message is! Map) {
      return '';
    }
    final content = message['content'];
    if (content is String) {
      return content;
    }
    if (content is List) {
      return content
          .whereType<Map<dynamic, dynamic>>()
          .map((part) => part['text']?.toString() ?? '')
          .join('\n');
    }
    return '';
  }
}
