class MigrationEndpoint {
  const MigrationEndpoint({
    required this.host,
    required this.port,
    required this.token,
  });

  final String host;
  final int port;
  final String token;

  String toQrPayload() {
    return Uri(
      scheme: 'bookkeeping',
      host: 'migrate',
      queryParameters: {
        'host': host,
        'port': '$port',
        'token': token,
      },
    ).toString();
  }

  static MigrationEndpoint? tryParse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    if (uri.scheme == 'bookkeeping' && uri.host == 'migrate') {
      return _fromQuery(uri.queryParameters);
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return _fromQuery({
        'host': uri.host,
        'port': '${uri.hasPort ? uri.port : 80}',
        'token': uri.queryParameters['token'] ?? '',
      });
    }
    return null;
  }

  static MigrationEndpoint? fromManual({
    required String host,
    required String port,
    required String token,
  }) {
    return _fromQuery({
      'host': host.trim(),
      'port': port.trim(),
      'token': token.trim(),
    });
  }

  static MigrationEndpoint? _fromQuery(Map<String, String> query) {
    final host = query['host']?.trim() ?? '';
    final token = query['token']?.trim() ?? '';
    final port = int.tryParse(query['port'] ?? '');
    if (host.isEmpty || token.isEmpty || port == null || port <= 0 || port > 65535) {
      return null;
    }
    return MigrationEndpoint(host: host, port: port, token: token);
  }
}
