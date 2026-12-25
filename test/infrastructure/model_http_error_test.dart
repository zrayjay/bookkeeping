import 'package:bookkeeping/infrastructure/model/model_http_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads vendor 429 code and message', () {
    final error = ModelHttpError.parse(
      429,
      '{"error":{"code":"1311","message":"当前订阅套餐暂未开放glm-5.3-flashx权限"}}',
    );
    expect(error.code, '1311');
    expect(error.userMessage, contains('暂未开放'));
    expect(error.retryable, isFalse);
  });

  test('retries transient rate limits', () {
    final error = ModelHttpError.parse(
      429,
      '{"error":{"code":"1305","message":"该模型当前访问量过大，请您稍后再试"}}',
    );
    expect(error.retryable, isTrue);
    expect(error.userMessage, contains('稍后再试'));
  });
}
