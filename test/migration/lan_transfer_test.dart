import 'dart:io';

import 'package:bookkeeping/core/error/app_failure.dart';
import 'package:bookkeeping/domain/migration/migration_endpoint.dart';
import 'package:bookkeeping/infrastructure/migration/lan_backup_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses QR payload and manual endpoint', () {
    const endpoint = MigrationEndpoint(host: '192.168.1.8', port: 17890, token: 'abcd1234');
    final parsed = MigrationEndpoint.tryParse(endpoint.toQrPayload());
    expect(parsed?.host, '192.168.1.8');
    expect(parsed?.port, 17890);
    expect(parsed?.token, 'abcd1234');
    expect(
      MigrationEndpoint.fromManual(host: '10.0.0.2', port: '8080', token: 'zz'),
      isNotNull,
    );
    expect(MigrationEndpoint.tryParse('not-a-code'), isNull);
  });

  test('LAN server can send backup bytes to the client', () async {
    final server = LanBackupServer();
    addTearDown(server.dispose);
    final endpoint = await server.start(const [1, 2, 3, 4, 5], allowLoopback: true);
    final downloaded = await const LanBackupClient().download(
      MigrationEndpoint(
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        token: endpoint.token,
      ),
    );
    expect(downloaded.requireValue, [1, 2, 3, 4, 5]);

    final rejected = await const LanBackupClient().download(
      MigrationEndpoint(
        host: InternetAddress.loopbackIPv4.address,
        port: endpoint.port,
        token: 'wrong-token',
      ),
    );
    expect(rejected.isFailure, isTrue);
    expect(rejected.failure.code, FailureCode.migrationFailed);
  });
}
