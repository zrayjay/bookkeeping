import 'dart:convert';

import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/ports/model_settings_store.dart';
import 'package:bookkeeping/domain/chat/entities/chat_completion.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_tool.dart';
import 'package:bookkeeping/infrastructure/model/openai_compatible_chat_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemorySettingsStore implements ModelSettingsStore {
  _MemorySettingsStore(this.settings);

  ModelSettings settings;

  @override
  Future<ModelSettings> load() async => settings;

  @override
  Future<void> save(ModelSettings settings) async {
    this.settings = settings;
  }
}

void main() {
  const settings = ModelSettings(
    enabled: true,
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    apiKey: 'test-key',
    model: 'glm-5.3-flashx',
    vendorId: 'zhipu',
  );

  test('surfaces vendor 429 message without retrying plan limits', () async {
    var calls = 0;
    final client = OpenAiCompatibleChatClient(
      _MemorySettingsStore(settings),
      client: MockClient((request) async {
        calls += 1;
        return http.Response(
          jsonEncode({
            'error': {
              'code': '1311',
              'message': '当前订阅套餐暂未开放glm-5.3-flashx权限',
            },
          }),
          429,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await client.complete(const [
      ChatMessage(role: ChatRole.user, content: 'hello'),
    ]);

    expect(calls, 1);
    expect(result, isA<Failure<ChatCompletion>>());
    expect((result as Failure<ChatCompletion>).failure.message, contains('暂未开放'));
  });

  test('retries zhipu coding endpoint after payg 1113', () async {
    final store = _MemorySettingsStore(settings);
    final urls = <String>[];
    final client = OpenAiCompatibleChatClient(
      store,
      client: MockClient((request) async {
        urls.add(request.url.toString());
        if (request.url.path.contains('/coding/paas/v4/')) {
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'ok'},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'error': {'code': '1113', 'message': '余额不足或无可用资源包,请充值。'},
          }),
          429,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await client.complete(const [
      ChatMessage(role: ChatRole.user, content: 'hello'),
    ]);

    expect(result, isA<Success<ChatCompletion>>());
    expect((result as Success<ChatCompletion>).value.content, 'ok');
    expect(urls, [
      'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      'https://open.bigmodel.cn/api/coding/paas/v4/chat/completions',
    ]);
    expect(store.settings.baseUrl, 'https://open.bigmodel.cn/api/coding/paas/v4');
    expect(store.settings.vendorId, 'zhipu_coding');
  });

  test('sends tools and reads tool calls from the model', () async {
    late Map<String, dynamic> body;
    final client = OpenAiCompatibleChatClient(
      _MemorySettingsStore(settings),
      client: MockClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '',
                  'tool_calls': [
                    {
                      'id': 'call-1',
                      'type': 'function',
                      'function': {
                        'name': 'query_ledger',
                        'arguments': '{"period":"month"}',
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await client.complete(
      const [ChatMessage(role: ChatRole.user, content: '这个月花了多少')],
      tools: const [
        ChatToolSpec(
          name: 'query_ledger',
          description: '查询收支',
          skillId: 'ledger_query',
          parameters: {'type': 'object', 'properties': <String, dynamic>{}},
        ),
      ],
    );

    expect(result, isA<Success<ChatCompletion>>());
    final completion = (result as Success<ChatCompletion>).value;
    expect(completion.toolCalls.single.name, 'query_ledger');
    expect(body['tools'], isA<List<dynamic>>());
    expect(body['tool_choice'], 'auto');
  });

  test('encodes tool results and falls back when tools are unsupported', () async {
    final bodies = <Map<String, dynamic>>[];
    final client = OpenAiCompatibleChatClient(
      _MemorySettingsStore(settings),
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(body);
        if (body.containsKey('tools')) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'tools is not supported'},
            }),
            400,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '普通回复'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final fallback = await client.complete(
      const [ChatMessage(role: ChatRole.user, content: '你好')],
      tools: const [
        ChatToolSpec(
          name: 'query_ledger',
          description: '查询收支',
          skillId: 'ledger_query',
          parameters: {'type': 'object', 'properties': <String, dynamic>{}},
        ),
      ],
    );
    expect((fallback as Success<ChatCompletion>).value.content, '普通回复');
    expect(bodies, hasLength(2));
    expect(bodies.last.containsKey('tools'), isFalse);

    bodies.clear();
    final encoded = OpenAiCompatibleChatClient(
      _MemorySettingsStore(settings),
      client: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'tool_calls': [
                    {
                      'id': 'call-9',
                      'function': {
                        'name': 'query_assets',
                        'arguments': {'unused': true},
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final toolResult = await encoded.complete(const [
      ChatMessage(
        role: ChatRole.assistant,
        content: '',
        toolCalls: [
          ChatToolCall(id: 'call-9', name: 'query_assets', arguments: '{}'),
        ],
      ),
      ChatMessage(
        role: ChatRole.tool,
        content: '{"total":"-¥18.50"}',
        toolCallId: 'call-9',
        name: 'query_assets',
      ),
    ]);
    final completion = (toolResult as Success<ChatCompletion>).value;
    expect(completion.toolCalls.single.name, 'query_assets');
    expect(completion.toolCalls.single.arguments, contains('unused'));
    final messages = bodies.single['messages'] as List<dynamic>;
    expect(messages.last['role'], 'tool');
    expect(messages.last['tool_call_id'], 'call-9');
  });
}
