class ModelSettings {
  const ModelSettings({
    required this.enabled,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.vendorId = '',
  });

  const ModelSettings.disabled()
      : enabled = false,
        baseUrl = '',
        apiKey = '',
        model = '',
        vendorId = '';

  final bool enabled;
  final String baseUrl;
  final String apiKey;
  final String model;
  final String vendorId;

  bool get isReady =>
      enabled &&
      baseUrl.trim().isNotEmpty &&
      model.trim().isNotEmpty &&
      (!apiKeyRequired || apiKey.trim().isNotEmpty);

  bool get apiKeyRequired {
    if (vendorId == 'ollama') return false;
    final host = baseUrl.toLowerCase();
    if (host.contains('127.0.0.1') || host.contains('localhost')) {
      return false;
    }
    if (host.contains('10.0.2.2')) {
      return false;
    }
    return true;
  }

  ModelSettings copyWith({
    bool? enabled,
    String? baseUrl,
    String? apiKey,
    String? model,
    String? vendorId,
  }) {
    return ModelSettings(
      enabled: enabled ?? this.enabled,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      vendorId: vendorId ?? this.vendorId,
    );
  }
}
