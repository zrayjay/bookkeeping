import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/capture/ports/model_catalog_cache.dart';

class DeviceModelCatalogCache implements ModelCatalogCache {
  static const _key = 'model_catalog_cache';

  @override
  Future<List<String>> load({
    required String vendorId,
    required String baseUrl,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const [];
      final models = decoded[_cacheKey(vendorId, baseUrl)];
      if (models is! List) return const [];
      return [
        for (final item in models)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save({
    required String vendorId,
    required String baseUrl,
    required List<String> models,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final current = <String, List<String>>{};
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is List) {
              current[entry.key.toString()] = [
                for (final item in value)
                  if (item is String && item.trim().isNotEmpty) item.trim(),
              ];
            }
          }
        }
      } catch (_) {}
    }
    current[_cacheKey(vendorId, baseUrl)] = [
      for (final model in models)
        if (model.trim().isNotEmpty) model.trim(),
    ];
    await prefs.setString(_key, jsonEncode(current));
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static String _cacheKey(String vendorId, String baseUrl) {
    var url = baseUrl.trim();
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return '${vendorId.trim()}|$url';
  }
}
