import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/capture/parsers/model_list_parser.dart';
import '../../domain/capture/ports/model_catalog.dart';

class OpenAiCompatibleModelCatalog implements ModelCatalog {
  OpenAiCompatibleModelCatalog({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<Result<List<String>>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    final url = baseUrl.trim();
    if (url.isEmpty) {
      return const Failure(AppFailure(FailureCode.modelFailed, '请先选择厂商或填写接口地址'));
    }

    try {
      final response = await _client
          .get(
            Uri.parse(_modelsUrl(url)),
            headers: {
              'Content-Type': 'application/json',
              if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await AppLog.warn('model', '获取模型失败，接口返回 ${response.statusCode}');
        return Failure(
          AppFailure(FailureCode.modelFailed, '获取模型失败，接口返回 ${response.statusCode}'),
        );
      }
      final parsed = ModelListParser.parse(utf8.decode(response.bodyBytes));
      if (parsed.isSuccess) {
        await AppLog.info('model', '获取到 ${parsed.requireValue.length} 个模型');
      } else {
        await AppLog.warn('model', parsed.failure.message);
      }
      return parsed;
    } on TimeoutException {
      await AppLog.warn('model', '获取模型超时');
      return const Failure(AppFailure(FailureCode.modelFailed, '获取模型超时，请检查网络后重试'));
    } catch (error, stack) {
      await AppLog.error('model', '获取模型失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.modelFailed, '获取模型失败：$error'));
    }
  }

  String _modelsUrl(String baseUrl) {
    var url = baseUrl.trim();
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.endsWith('/models')) {
      return url;
    }
    if (url.endsWith('/chat/completions')) {
      url = url.substring(0, url.length - '/chat/completions'.length);
    }
    return '$url/models';
  }
}
