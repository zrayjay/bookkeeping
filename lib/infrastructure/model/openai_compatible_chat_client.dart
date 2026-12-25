import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../domain/chat/entities/chat_completion.dart';
import '../../domain/chat/entities/chat_message.dart';
import '../../domain/chat/entities/chat_tool.dart';
import '../../domain/chat/ports/model_chat_client.dart';
import 'model_http_error.dart';
import 'zhipu_endpoint.dart';

class OpenAiCompatibleChatClient implements ModelChatClient {
  OpenAiCompatibleChatClient(
    this._settingsStore, {
    http.Client? client,
  }) : _client = client ?? http.Client();

  final ModelSettingsStore _settingsStore;
  final http.Client _client;

  @override
  Future<Result<ChatCompletion>> complete(
    List<ChatMessage> messages, {
    List<ChatToolSpec> tools = const [],
  }) async {
    final settings = await _settingsStore.load();
    if (!settings.isReady) {
      return const Failure(AppFailure(FailureCode.modelFailed, '还没有配置可用的模型'));
    }
    if (messages.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '请先输入要问的内容'));
    }

    try {
      var baseUrl = settings.baseUrl;
      var activeTools = tools;
      var posted = await _post(
        settings: settings,
        baseUrl: baseUrl,
        messages: messages,
        tools: activeTools,
      );
      if (activeTools.isNotEmpty && posted.error != null && _toolsUnsupported(posted.error!)) {
        await AppLog.warn('chat', '当前接口不支持工具调用，改为普通对话');
        activeTools = const [];
        posted = await _post(
          settings: settings,
          baseUrl: baseUrl,
          messages: messages,
          tools: activeTools,
        );
      }
      if (posted.error?.code == '1113') {
        final fallback = ZhipuEndpoint.codingFallback(baseUrl);
        if (fallback != null) {
          await AppLog.warn('chat', '按量接口余额不足，改试编程套餐接口');
          final coding = await _post(
            settings: settings,
            baseUrl: fallback,
            messages: messages,
            tools: activeTools,
          );
          if (coding.response != null &&
              coding.response!.statusCode >= 200 &&
              coding.response!.statusCode < 300) {
            await _settingsStore.save(
              settings.copyWith(baseUrl: fallback, vendorId: 'zhipu_coding'),
            );
            await AppLog.info('chat', '已改用智谱编程套餐接口');
            posted = coding;
            baseUrl = fallback;
          } else if (coding.error != null) {
            posted = coding;
          }
        }
      }
      if (posted.error != null) {
        final error = posted.error!;
        await AppLog.warn(
          'chat',
          '聊天接口返回 ${error.statusCode}',
          detail: [
            if (error.code.isNotEmpty) 'code=${error.code}',
            if (error.message.isNotEmpty) error.message,
            'url=${ZhipuEndpoint.normalize(baseUrl)}',
          ].join(' '),
        );
        return Failure(AppFailure(FailureCode.modelFailed, error.userMessage));
      }

      final response = posted.response!;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) {
        return const Failure(AppFailure(FailureCode.modelFailed, '聊天接口返回格式不正确'));
      }
      final completion = _readCompletion(decoded['choices']);
      if (completion.content.trim().isEmpty && !completion.hasToolCalls) {
        return const Failure(AppFailure(FailureCode.modelFailed, '模型没有返回内容'));
      }
      await AppLog.info(
        'chat',
        completion.hasToolCalls ? '模型请求调用工具' : '模型已回复',
      );
      return Success(completion);
    } on TimeoutException {
      await AppLog.warn('chat', '聊天请求超时');
      return const Failure(AppFailure(FailureCode.modelFailed, '聊天超时，请检查网络后重试'));
    } on AppFailure catch (failure) {
      await AppLog.warn('chat', failure.message);
      return Failure(failure);
    } catch (error, stack) {
      await AppLog.error('chat', '聊天失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.modelFailed, '聊天失败：$error'));
    }
  }

  Future<({http.Response? response, ModelHttpError? error})> _post({
    required ModelSettings settings,
    required String baseUrl,
    required List<ChatMessage> messages,
    required List<ChatToolSpec> tools,
  }) async {
    late http.Response response;
    for (var attempt = 0; attempt < 3; attempt++) {
      response = await _client
          .post(
            Uri.parse(_completionsUrl(baseUrl)),
            headers: {
              'Content-Type': 'application/json',
              if (settings.apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${settings.apiKey.trim()}',
            },
            body: jsonEncode({
              'model': settings.model.trim(),
              'temperature': 0.3,
              'messages': [for (final message in messages) _encodeMessage(message)],
              if (tools.isNotEmpty)
                'tools': [
                  for (final tool in tools)
                    {
                      'type': 'function',
                      'function': {
                        'name': tool.name,
                        'description': tool.description,
                        'parameters': tool.parameters,
                      },
                    },
                ],
              if (tools.isNotEmpty) 'tool_choice': 'auto',
            }),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return (response: response, error: null);
      }
      final error = ModelHttpError.parse(response.statusCode, utf8.decode(response.bodyBytes));
      if (!error.retryable || attempt == 2) {
        return (response: response, error: error);
      }
      await AppLog.warn('chat', '聊天接口限流，准备重试', detail: 'attempt=${attempt + 1} code=${error.code}');
      await Future<void>.delayed(Duration(milliseconds: 1200 * (attempt + 1)));
    }
    return (
      response: response,
      error: ModelHttpError.parse(response.statusCode, utf8.decode(response.bodyBytes)),
    );
  }

  Map<String, dynamic> _encodeMessage(ChatMessage message) {
    switch (message.role) {
      case ChatRole.system:
        return {'role': 'system', 'content': message.content};
      case ChatRole.user:
        return {'role': 'user', 'content': message.content};
      case ChatRole.tool:
        return {
          'role': 'tool',
          'tool_call_id': message.toolCallId ?? '',
          'content': message.content,
        };
      case ChatRole.assistant:
        return {
          'role': 'assistant',
          'content': message.content,
          if (message.toolCalls.isNotEmpty)
            'tool_calls': [
              for (final call in message.toolCalls)
                {
                  'id': call.id,
                  'type': 'function',
                  'function': {
                    'name': call.name,
                    'arguments': call.arguments,
                  },
                },
            ],
        };
    }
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

  ChatCompletion _readCompletion(Object? choices) {
    if (choices is! List || choices.isEmpty) {
      return const ChatCompletion(content: '');
    }
    final first = choices.first;
    if (first is! Map) {
      return const ChatCompletion(content: '');
    }
    final message = first['message'];
    if (message is! Map) {
      return const ChatCompletion(content: '');
    }
    return ChatCompletion(
      content: _readContent(message['content']).trim(),
      toolCalls: _readToolCalls(message),
    );
  }

  List<ChatToolCall> _readToolCalls(Map<dynamic, dynamic> message) {
    final raw = message['tool_calls'];
    if (raw is List) {
      return [
        for (var i = 0; i < raw.length; i++)
          if (raw[i] is Map) _readToolCall(raw[i] as Map, i),
      ].where((item) => item.name.isNotEmpty).toList();
    }
    final legacy = message['function_call'];
    if (legacy is Map) {
      final call = _readToolCall({'id': 'legacy-0', 'function': legacy}, 0);
      return call.name.isEmpty ? const [] : [call];
    }
    return const [];
  }

  ChatToolCall _readToolCall(Map<dynamic, dynamic> raw, int index) {
    final function = raw['function'];
    final payload = function is Map ? function : raw;
    final arguments = payload['arguments'];
    return ChatToolCall(
      id: (raw['id']?.toString().trim().isNotEmpty ?? false) ? raw['id'].toString() : 'call-$index',
      name: payload['name']?.toString() ?? '',
      arguments: arguments is String ? arguments : jsonEncode(arguments ?? {}),
    );
  }

  String _readContent(Object? content) {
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

  bool _toolsUnsupported(ModelHttpError error) {
    final text = '${error.code} ${error.message}'.toLowerCase();
    return error.statusCode == 400 &&
        (text.contains('tool') || text.contains('function') || text.contains('tool_choice'));
  }
}
