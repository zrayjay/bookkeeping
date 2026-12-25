abstract class ModelCatalogCache {
  Future<List<String>> load({
    required String vendorId,
    required String baseUrl,
  });

  Future<void> save({
    required String vendorId,
    required String baseUrl,
    required List<String> models,
  });

  Future<void> clear();

  Future<Map<String, List<String>>> dump();

  Future<void> replaceAll(Map<String, List<String>> catalogs);
}
