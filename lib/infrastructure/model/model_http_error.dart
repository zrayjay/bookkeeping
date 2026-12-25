import 'dart:convert';

class ModelHttpError {
  const ModelHttpError({
    required this.statusCode,
    this.code = '',
    this.message = '',
  });

  final int statusCode;
  final String code;
  final String message;

  bool get retryable {
    if (statusCode != 429) return false;
    return code.isEmpty || code == '1302' || code == '1305';
  }

  String get userMessage {
    if (code == '1113') {
      return '按量接口提示余额不足。若额度在 GLM Coding Plan，请改用编程套餐接口';
    }
    if (message.trim().isNotEmpty) {
      return message.trim();
    }
    switch (code) {
      case '1113':
        return '按量接口提示余额不足。若额度在 GLM Coding Plan，请改用编程套餐接口';
      case '1302':
        return '请求太频繁，请稍后再试';
      case '1305':
        return '该模型当前访问量过大，请稍后再试';
      case '1308':
      case '1310':
      case '1316':
      case '1317':
        return '当前额度已用完，请等待限额重置后再试';
      case '1311':
        return '当前套餐暂未开放该模型，请改用套餐支持的模型';
      default:
        if (statusCode == 429) {
          return '模型请求过于频繁或额度不足，请稍后再试';
        }
        if (statusCode == 401 || statusCode == 403) {
          return '模型接口认证失败，请检查 API Key';
        }
        return '聊天接口返回 $statusCode';
    }
  }

  static ModelHttpError parse(int statusCode, String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final error = decoded['error'];
        if (error is Map) {
          return ModelHttpError(
            statusCode: statusCode,
            code: error['code']?.toString() ?? '',
            message: error['message']?.toString() ?? '',
          );
        }
        return ModelHttpError(
          statusCode: statusCode,
          code: decoded['code']?.toString() ?? '',
          message: decoded['message']?.toString() ?? decoded['msg']?.toString() ?? '',
        );
      }
    } catch (_) {}
    return ModelHttpError(statusCode: statusCode);
  }
}
