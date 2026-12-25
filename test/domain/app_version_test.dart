import 'package:bookkeeping/core/app_version.dart';
import 'package:bookkeeping/domain/update/parsers/github_release_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('compares github tags with local versions', () {
    expect(AppVersion.normalize('v1.2.3+4'), '1.2.3');
    expect(AppVersion.isNewer('v1.0.1', '1.0.0'), isTrue);
    expect(AppVersion.isNewer('1.0.0', '1.0.0'), isFalse);
    expect(AppVersion.compare('1.0.0', '1.0.1'), lessThan(0));
  });

  test('parses latest github release and apk asset', () {
    const raw = '''
{
  "tag_name": "v1.2.0",
  "name": "1.2.0",
  "body": "修复记账问题",
  "html_url": "https://github.com/zrayjay/bookkeeping/releases/tag/v1.2.0",
  "draft": false,
  "published_at": "2026-12-23T08:00:00Z",
  "assets": [
    {
      "name": "bookkeeping-1.2.0.apk",
      "browser_download_url": "https://github.com/zrayjay/bookkeeping/releases/download/v1.2.0/bookkeeping-1.2.0.apk",
      "size": 2048
    }
  ]
}
''';
    final result = GithubReleaseParser.parse(raw);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue.version, '1.2.0');
    expect(result.requireValue.hasApk, isTrue);
    expect(result.requireValue.apkName, 'bookkeeping-1.2.0.apk');
  });
}
