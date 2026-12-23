import '../../../core/result/result.dart';

abstract class ModelCatalog {
  Future<Result<List<String>>> listModels({
    required String baseUrl,
    required String apiKey,
  });
}
