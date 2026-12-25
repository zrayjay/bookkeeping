import 'dart:io';

import 'package:bookkeeping/core/error/app_failure.dart';
import 'package:bookkeeping/domain/migration/migration_endpoint.dart';
import 'package:bookkeeping/infrastructure/migration/lan_backup_transfer.dart';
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
}
