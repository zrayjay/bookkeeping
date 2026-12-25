class ZhipuEndpoint {
  static const payg = 'https://open.bigmodel.cn/api/paas/v4';
  static const coding = 'https://open.bigmodel.cn/api/coding/paas/v4';

  static String normalize(String url) {
    var value = url.trim();
    if (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.endsWith('/chat/completions')) {
      value = value.substring(0, value.length - '/chat/completions'.length);
    }
    return value;
  }

  static bool isPayAsYouGo(String url) => normalize(url) == payg;

  static String? codingFallback(String url) => isPayAsYouGo(url) ? coding : null;
}
