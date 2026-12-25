import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../domain/migration/ledger_backup.dart';
import '../../domain/migration/migration_endpoint.dart';

class LanBackupServer {
  HttpServer? _server;
  List<int> _bytes = const [];
  String _token = '';
  final _downloaded = StreamController<void>.broadcast();

  Stream<void> get downloaded => _downloaded.stream;
  bool get isRunning => _server != null;

  Future<MigrationEndpoint> start(List<int> bytes, {bool allowLoopback = false}) async {
    await stop();
    final host = await findLanIPv4() ?? (allowLoopback ? InternetAddress.loopbackIPv4.address : null);
    if (host == null) {
      throw const AppFailure(FailureCode.migrationFailed, '请先让两台手机连接同一个 Wi-Fi，或打开其中一台的热点');
    }
    _bytes = bytes;
    _token = _randomToken();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server = server;
    server.listen(_handle);
    return MigrationEndpoint(host: host, port: server.port, token: _token);
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _bytes = const [];
    _token = '';
    await server?.close(force: true);
  }

  Future<void> dispose() async {
    await stop();
    await _downloaded.close();
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method != 'GET' || request.uri.path != '/backup') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final headerToken = request.headers.value('x-bookkeeping-token') ?? '';
      final queryToken = request.uri.queryParameters['token'] ?? '';
      final provided = headerToken.isNotEmpty ? headerToken : queryToken;
      if (provided != _token || _token.isEmpty) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      request.response.add(_bytes);
      await request.response.close();
      if (!_downloaded.isClosed) {
        _downloaded.add(null);
      }
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  String _randomToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(8, (_) => random.nextInt(256));
    return bytes.map((item) => item.toRadixString(16).padLeft(2, '0')).join();
  }
}

class LanBackupClient {
  const LanBackupClient();

  Future<Result<List<int>>> download(MigrationEndpoint endpoint) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri(
        scheme: 'http',
        host: endpoint.host,
        port: endpoint.port,
        path: '/backup',
      );
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      request.headers.set('X-Bookkeeping-Token', endpoint.token);
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '连接旧手机失败，请确认两台手机在同一网络，且旧手机仍停留在发送页。如果系统询问本地网络权限，请选择允许。也可以改用备份文件迁移。'));
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        builder.add(chunk);
        if (builder.length > BackupLimits.maxFileBytes) {
          return const Failure(AppFailure(FailureCode.migrationFailed, '备份文件超过 20 MB'));
        }
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '备份文件是空的'));
      }
      return Success(bytes);
    } on AppFailure catch (failure) {
      return Failure(failure);
    } catch (_) {
      return const Failure(AppFailure(FailureCode.migrationFailed, '连接旧手机失败，请确认两台手机在同一网络，且旧手机仍停留在发送页。如果系统询问本地网络权限，请选择允许。也可以改用备份文件迁移。'));
    } finally {
      client.close(force: true);
    }
  }
}

Future<String?> findLanIPv4() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLinkLocal: false,
  );
  final candidates = <String>[];
  for (final iface in interfaces) {
    for (final addr in iface.addresses) {
      if (addr.isLoopback || isEmulatorGuestIPv4(addr.address)) continue;
      candidates.add(addr.address);
    }
  }
  final privateLan = candidates.where(_isPrivateLan).toList()
    ..sort((a, b) => _lanScore(a).compareTo(_lanScore(b)));
  if (privateLan.isNotEmpty) return privateLan.first;
  return candidates.isEmpty ? null : candidates.first;
}

bool isEmulatorGuestIPv4(String ip) {
  return ip == '10.0.2.15' || ip == '10.0.3.15';
}

bool _isPrivateLan(String ip) {
  if (ip.startsWith('192.168.') || ip.startsWith('10.')) return true;
  if (!ip.startsWith('172.')) return false;
  final parts = ip.split('.');
  if (parts.length < 2) return false;
  final second = int.tryParse(parts[1]) ?? -1;
  return second >= 16 && second <= 31;
}

int _lanScore(String ip) {
  if (ip.startsWith('192.168.')) return 0;
  if (ip.startsWith('10.')) return 1;
  if (_isPrivateLan(ip)) return 2;
  return 3;
}
