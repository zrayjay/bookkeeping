class AppRelease {
  const AppRelease({
    required this.tagName,
    required this.version,
    required this.name,
    required this.notes,
    required this.htmlUrl,
    this.apkName = '',
    this.apkUrl = '',
    this.apkSize = 0,
    this.publishedAt,
  });

  final String tagName;
  final String version;
  final String name;
  final String notes;
  final String htmlUrl;
  final String apkName;
  final String apkUrl;
  final int apkSize;
  final DateTime? publishedAt;

  bool get hasApk => apkUrl.trim().isNotEmpty;
}
