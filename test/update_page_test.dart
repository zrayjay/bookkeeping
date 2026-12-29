import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/domain/update/entities/app_release.dart';
import 'package:bookkeeping/domain/update/ports/release_catalog.dart';
import 'package:bookkeeping/features/settings/update_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalog implements ReleaseCatalog {
  _FakeCatalog(this.release);

  final AppRelease? release;

  @override
  Future<Result<AppRelease?>> latest() async => Success(release);
}

void main() {
  testWidgets('shows newer github release and download action', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          releaseCatalogProvider.overrideWithValue(
            _FakeCatalog(
              const AppRelease(
                tagName: 'v1.1.0',
                version: '1.1.0',
                name: '1.1.0',
                notes: '增加版本更新',
                htmlUrl: 'https://github.com/zrayjay/bookkeeping/releases/tag/v1.1.0',
                apkName: 'bookkeeping.apk',
                apkUrl: 'https://example.com/bookkeeping.apk',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const UpdatePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0.0.1'), findsOneWidget);
    expect(find.text('发现新版本 1.1.0，可以下载安装'), findsOneWidget);
    expect(find.text('下载并安装'), findsOneWidget);
    expect(find.text('增加版本更新'), findsOneWidget);
  });

  testWidgets('shows empty state when github has no release', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          releaseCatalogProvider.overrideWithValue(_FakeCatalog(null)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const UpdatePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('没有找到可用的 Release。请确认仓库已公开，并且已经发布最新版本。'), findsOneWidget);
    expect(find.text('下载并安装'), findsNothing);
  });

  testWidgets('ios opens the release page instead of installing an apk', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          releaseCatalogProvider.overrideWithValue(
            _FakeCatalog(
              const AppRelease(
                tagName: 'v1.1.0',
                version: '1.1.0',
                name: '1.1.0',
                notes: '增加版本更新',
                htmlUrl: 'https://github.com/zrayjay/bookkeeping/releases/tag/v1.1.0',
                apkName: 'bookkeeping.apk',
                apkUrl: 'https://example.com/bookkeeping.apk',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const UpdatePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('发现新版本 1.1.0，请打开发布页更新'), findsOneWidget);
    expect(find.text('打开发布页'), findsOneWidget);
    expect(find.text('下载并安装'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
