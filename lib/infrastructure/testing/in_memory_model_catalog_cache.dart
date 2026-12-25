import '../../domain/capture/ports/model_catalog_cache.dart';

class InMemoryModelCatalogCache implements ModelCatalogCache {
  final _store = <String, List<String>>{};

  @override
  Future<List<String>> load({
    required String vendorId,
    required String baseUrl,
  }) async {
    return List<String>.from(_store[_cacheKey(vendorId, baseUrl)] ?? const []);
  }

  @override
  Future<void> save({
    required String vendorId,
    required String baseUrl,
    required List<String> models,
  }) async {
    _store[_cacheKey(vendorId, baseUrl)] = List<String>.from(models);
  }

  @override
  Future<void> clear() async {
    _store.clear();
  }

  @override
  Future<Map<String, List<String>>> dump() async {
    return {
      for (final entry in _store.entries) entry.key: List<String>.from(entry.value),
    };
  }

  @override
  Future<void> replaceAll(Map<String, List<String>> catalogs) async {
    _store
      ..clear()
      ..addAll({
        for (final entry in catalogs.entries) entry.key: List<String>.from(entry.value),
      });
  }

  static String _cacheKey(String vendorId, String baseUrl) {
    var url = baseUrl.trim();
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return '${vendorId.trim()}|$url';
  }
}
