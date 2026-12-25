import 'dart:convert';
import 'dart:io';

import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/error/app_failure.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/domain/migration/migration_endpoint.dart';
import 'package:bookkeeping/infrastructure/migration/lan_backup_transfer.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rejects incomplete QR, http and manual endpoints', () {
    expect(MigrationEndpoint.tryParse(''), isNull);
    expect(MigrationEndpoint.tryParse('bookkeeping://migrate?host=192.168.1.8&port=17890'), isNull);
    expect(MigrationEndpoint.tryParse('bookkeeping://migrate?host=&port=17890&token=abc'), isNull);
    expect(MigrationEndpoint.tryParse('bookkeeping://other?host=192.168.1.8&port=17890&token=abc'), isNull);
    expect(MigrationEndpoint.tryParse('ftp://192.168.1.8:17890?token=abc'), isNull);
    expect(MigrationEndpoint.fromManual(host: '192.168.1.8', port: '0', token: 'abc'), isNull);
    expect(MigrationEndpoint.fromManual(host: '192.168.1.8', port: '65536', token: 'abc'), isNull);
    expect(MigrationEndpoint.fromManual(host: '192.168.1.8', port: 'abc', token: 'abc'), isNull);
    expect(MigrationEndpoint.fromManual(host: '  ', port: '17890', token: 'abc'), isNull);
    expect(MigrationEndpoint.fromManual(host: '192.168.1.8', port: '17890', token: '  '), isNull);
    expect(
      MigrationEndpoint.fromManual(host: ' 10.0.0.2 ', port: ' 8080 ', token: ' zz '),
      isNotNull,
    );
  });

  test('parses http QR payload with explicit port and token', () {
    final parsed = MigrationEndpoint.tryParse('http://192.168.1.8:17890/backup?token=abcd1234');
    expect(parsed?.host, '192.168.1.8');
    expect(parsed?.port, 17890);
    expect(parsed?.token, 'abcd1234');
  });

  test('LAN server rejects wrong path, method and token, and accepts query token', () async {
    final server = LanBackupServer();
    addTearDown(server.dispose);
    final endpoint = await server.start(const [9, 8, 7], allowLoopback: true);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    Future<int> status(String method, String path, {String? header, String? query}) async {
      final uri = Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        path: path,
        queryParameters: query == null ? null : {'token': query},
      );
      final request = await client.openUrl(method, uri);
      if (header != null) {
        request.headers.set('X-Bookkeeping-Token', header);
      }
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    expect(await status('GET', '/other', header: endpoint.token), 404);
    expect(await status('POST', '/backup', header: endpoint.token), 404);
    expect(await status('GET', '/backup', header: 'wrong'), 403);
    expect(await status('GET', '/backup'), 403);

    final queryOk = await const LanBackupClient().download(
      MigrationEndpoint(
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        token: endpoint.token,
      ),
    );
    expect(queryOk.requireValue, [9, 8, 7]);

    final viaQuery = await status('GET', '/backup', query: endpoint.token);
    expect(viaQuery, 200);
  });

  test('LAN client reports failure after server stops', () async {
    final server = LanBackupServer();
    final endpoint = await server.start(const [1], allowLoopback: true);
    await server.stop();
    final downloaded = await const LanBackupClient().download(
      MigrationEndpoint(
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        token: endpoint.token,
      ),
    );
    expect(downloaded.isFailure, isTrue);
    expect(downloaded.failure.code, FailureCode.migrationFailed);
    await server.dispose();
  });

  test('LAN server notifies listeners after a successful download', () async {
    final server = LanBackupServer();
    addTearDown(server.dispose);
    final endpoint = await server.start(const [4, 5], allowLoopback: true);
    final received = server.downloaded.first;
    await const LanBackupClient().download(
      MigrationEndpoint(
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        token: endpoint.token,
      ),
    );
    await received.timeout(const Duration(seconds: 2));
  });

  test('emulator guest addresses are not treated as shareable LAN IPs', () {
    expect(isEmulatorGuestIPv4('10.0.2.15'), isTrue);
    expect(isEmulatorGuestIPv4('10.0.3.15'), isTrue);
    expect(isEmulatorGuestIPv4('192.168.1.8'), isFalse);
    expect(isEmulatorGuestIPv4('10.0.2.2'), isFalse);
  });

  test('LAN transfer carries a full app backup that can be restored', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final history = InMemoryChatHistoryStore();
    await history.save(const [
      ChatMessage(role: ChatRole.user, content: '这个月花了多少'),
      ChatMessage(role: ChatRole.assistant, content: '这个月支出 18.50 元'),
    ]);
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://example.com/v1',
          apiKey: 'sk-secret',
          model: 'glm-4.5',
          vendorId: 'zhipu',
        ),
      ),
      clock: FixedClock(DateTime(2026, 12, 25, 18, 30)),
      assistantStore: InMemoryAssistantProfileStore(const AssistantProfile(name: '阿账')),
      faqStore: InMemoryChatFaqStore(const [
        ChatFaq(id: 'faq_custom', text: '今天午饭花了多少', sortOrder: 1),
      ]),
      skillStore: InMemoryChatSkillStore({'analysis'}),
      historyStore: history,
      catalogCache: InMemoryModelCatalogCache(),
    ).call();
    expect(exported.isSuccess, isTrue);
    expect(utf8.decode(exported.requireValue), isNot(contains('sk-secret')));

    final server = LanBackupServer();
    addTearDown(server.dispose);
    final endpoint = await server.start(exported.requireValue, allowLoopback: true);
    final downloaded = await const LanBackupClient().download(
      MigrationEndpoint(
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        token: endpoint.token,
      ),
    );
    expect(downloaded.isSuccess, isTrue);
    expect(downloaded.requireValue, exported.requireValue);

    final preview = PreviewLedgerBackup().call(
      PickedBackupFile(name: '来自另一台手机', bytes: downloaded.requireValue),
    );
    expect(preview.isSuccess, isTrue);
    expect(preview.requireValue.backup.assistantName, '阿账');
    expect(preview.requireValue.backup.chatHistory, hasLength(2));
    expect(const LedgerBackupCodec().decode(downloaded.requireValue).requireValue.includesAppData, isTrue);
  });
}
