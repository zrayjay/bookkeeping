import 'dart:convert';

import '../../../core/error/app_failure.dart';
import '../../../core/result/result.dart';

class ModelListParser {
  static Result<List<String>> parse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      final ids = <String>{};
      if (decoded is Map) {
        _collect(decoded['data'], ids);
        _collect(decoded['models'], ids);
      } else if (decoded is List) {
        _collect(decoded, ids);
      }
      final models = ids.toList()..sort();
      if (models.isEmpty) {
        return const Failure(AppFailure(FailureCode.modelFailed, '没有获取到可用模型'));
      }
      return Success(models);
    } on FormatException {
      return const Failure(AppFailure(FailureCode.modelFailed, '模型列表返回格式不正确'));
    }
  }

  static void _collect(Object? source, Set<String> ids) {
    if (source is! List) {
      return;
    }
    for (final item in source) {
      if (item is String && item.trim().isNotEmpty) {
        ids.add(item.trim());
        continue;
      }
      if (item is Map) {
        final id = (item['id'] ?? item['name'] ?? item['model'])?.toString().trim() ?? '';
        if (id.isNotEmpty) {
          ids.add(id);
        }
      }
    }
  }
}
