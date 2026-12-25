import '../../platform/app_platform.dart';
import '../entities/model_settings.dart';
import '../entities/model_vendor.dart';

/// 按平台整理模型接口地址。Android 模拟器、iPhone 真机和本机回环地址含义不同。
class ModelEndpointPolicy {
  const ModelEndpointPolicy(this.platform);

  final AppPlatform platform;

  String defaultBaseUrl(ModelVendor vendor) {
    if (platform.isIOS && vendor.id == 'ollama') {
      return '';
    }
    return vendor.baseUrl;
  }

  ModelSettings adaptLoaded(ModelSettings settings) {
    final adapted = adaptLoadedUrl(settings.baseUrl, vendorId: settings.vendorId);
    if (adapted == settings.baseUrl) {
      return settings;
    }
    return settings.copyWith(baseUrl: adapted);
  }

  String adaptLoadedUrl(String baseUrl, {String vendorId = ''}) {
    final url = baseUrl.trim();
    if (url.isEmpty) {
      return url;
    }
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (platform.isIOS && host == '10.0.2.2') {
      return '';
    }
    if (platform.isIOS && vendorId == 'ollama' && _isLoopback(host)) {
      return url;
    }
    return url;
  }

  String? validate(String baseUrl) {
    final url = baseUrl.trim();
    if (url.isEmpty) {
      return '请先选择厂商或填写接口地址';
    }
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return '接口地址需要以 http:// 或 https:// 开头';
    }
    if (platform.isIOS && uri.isScheme('http') && !_allowsCleartext(uri.host)) {
      return 'iOS 上公网接口请使用 HTTPS。局域网里的 HTTP 地址可以继续用。';
    }
    if (platform.isIOS && uri.host == '10.0.2.2') {
      return '10.0.2.2 是 Android 模拟器地址。iPhone 请填写电脑的局域网 IP。';
    }
    return null;
  }

  bool _allowsCleartext(String host) {
    final value = host.toLowerCase();
    if (_isLoopback(value) || value.endsWith('.local')) {
      return true;
    }
    final ipv4 = _parseIpv4(value);
    if (ipv4 != null) {
      return _isPrivateIpv4(ipv4);
    }
    return _isUniqueLocalIpv6(value);
  }

  bool _isLoopback(String host) {
    return host == '127.0.0.1' || host == 'localhost' || host == '::1';
  }

  List<int>? _parseIpv4(String host) {
    final parts = host.split('.');
    if (parts.length != 4) {
      return null;
    }
    final octets = <int>[];
    for (final part in parts) {
      if (part.isEmpty || (part.length > 1 && part.startsWith('0'))) {
        return null;
      }
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) {
        return null;
      }
      octets.add(value);
    }
    return octets;
  }

  bool _isPrivateIpv4(List<int> octets) {
    if (octets[0] == 10 || octets[0] == 127) {
      return true;
    }
    if (octets[0] == 192 && octets[1] == 168) {
      return true;
    }
    return octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31;
  }

  bool _isUniqueLocalIpv6(String host) {
    if (!host.contains(':')) {
      return false;
    }
    final first = host.split(':').first;
    if (first.length < 2) {
      return false;
    }
    return first.startsWith('fc') || first.startsWith('fd');
  }
}
