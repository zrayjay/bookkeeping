class AppVersion {
  static const current = '1.0.0';
  static const githubOwner = 'zrayjay';
  static const githubRepo = 'bookkeeping';

  static String normalize(String raw) {
    var value = raw.trim();
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    final plus = value.indexOf('+');
    if (plus >= 0) {
      value = value.substring(0, plus);
    }
    final dash = value.indexOf('-');
    if (dash >= 0) {
      value = value.substring(0, dash);
    }
    return value;
  }

  static int compare(String left, String right) {
    final a = _parts(normalize(left));
    final b = _parts(normalize(right));
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }

  static bool isNewer(String latest, String current) => compare(latest, current) > 0;

  static List<int> _parts(String version) {
    return [
      for (final part in version.split('.')) int.tryParse(part) ?? 0,
    ];
  }
}
