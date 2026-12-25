import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/ports/model_catalog.dart';
import 'package:bookkeeping/features/settings/model_settings_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalog implements ModelCatalog {
  int calls = 0;

  @override
  Future<Result<List<String>>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    calls += 1;
    return const Success(['alpha-model', 'beta-model']);
  }
}

void main() {
  testWidgets('vendor chips keep size and fetched models default to the first dropdown item', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
          modelCatalogCacheProvider.overrideWithValue(InMemoryModelCatalogCache()),
          modelCatalogProvider.overrideWithValue(_FakeCatalog()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ModelSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final openai = tester.getSize(find.widgetWithText(ChoiceChip, 'OpenAI'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'DeepSeek'));
    await tester.pumpAndSettle();
    final deepseek = tester.getSize(find.widgetWithText(ChoiceChip, 'DeepSeek'));
    final openaiAfter = tester.getSize(find.widgetWithText(ChoiceChip, 'OpenAI'));
    expect(openaiAfter, openai);
    expect(deepseek.width, greaterThan(0));

    final urlBefore = tester.getTopLeft(find.widgetWithText(TextField, '接口地址'));
    await tester.tap(find.widgetWithText(ChoiceChip, '通义千问'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.widgetWithText(TextField, '接口地址')), urlBefore);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'sk-test');
    await tester.tap(find.text('获取模型'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();

    expect(find.text('alpha-model'), findsOneWidget);
    expect(find.text('beta-model'), findsNothing);
    expect(find.text('筛选模型'), findsNothing);

    await tester.tap(find.text('alpha-model'));
    await tester.pumpAndSettle();
    expect(find.text('选择模型'), findsOneWidget);
    await tester.tap(find.text('beta-model'));
    await tester.pumpAndSettle();
    expect(find.text('beta-model'), findsOneWidget);
    expect(find.text('选择模型'), findsNothing);
  });

  testWidgets('saved model list can be switched without fetching again', (tester) async {
    final catalog = _FakeCatalog();
    final cache = InMemoryModelCatalogCache();
    await cache.save(
      vendorId: 'zhipu_coding',
      baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
      models: const ['glm-5.4', 'glm-5.3-flashx'],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(
              const ModelSettings(
                enabled: true,
                baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
                apiKey: 'test-key',
                model: 'glm-5.4',
                vendorId: 'zhipu_coding',
              ),
            ),
          ),
          modelCatalogCacheProvider.overrideWithValue(cache),
          modelCatalogProvider.overrideWithValue(catalog),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ModelSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(catalog.calls, 0);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('glm-5.4'), findsOneWidget);

    await tester.tap(find.text('glm-5.4'));
    await tester.pumpAndSettle();
    expect(find.text('选择模型'), findsOneWidget);
    expect(find.text('glm-5.3-flashx'), findsOneWidget);
    await tester.tap(find.text('glm-5.3-flashx'));
    await tester.pumpAndSettle();
    expect(find.text('glm-5.3-flashx'), findsOneWidget);
    expect(find.text('选择模型'), findsNothing);
    expect(catalog.calls, 0);
  });

  testWidgets('clearing model cache forces the next switch to fetch again', (tester) async {
    final catalog = _FakeCatalog();
    final cache = InMemoryModelCatalogCache();
    await cache.save(
      vendorId: 'zhipu_coding',
      baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
      models: const ['glm-5.4', 'glm-5.3-flashx'],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelSettingsStoreProvider.overrideWithValue(
            InMemoryModelSettingsStore(
              const ModelSettings(
                enabled: true,
                baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
                apiKey: 'test-key',
                model: 'glm-5.4',
                vendorId: 'zhipu_coding',
              ),
            ),
          ),
          modelCatalogCacheProvider.overrideWithValue(cache),
          modelCatalogProvider.overrideWithValue(catalog),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ModelSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();

    await tester.tap(find.text('清除模型缓存'));
    await tester.pumpAndSettle();
    expect(find.text('会删除本机保存的模型列表。当前已选模型和 API Key 会保留，下次切换模型时会重新获取。'), findsOneWidget);
    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();

    expect(
      await cache.load(
        vendorId: 'zhipu_coding',
        baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
      ),
      isEmpty,
    );
    expect(find.text('glm-5.4'), findsOneWidget);
    expect(catalog.calls, 0);

    await tester.tap(find.text('glm-5.4'));
    await tester.pumpAndSettle();
    expect(catalog.calls, 1);
    expect(find.text('选择模型'), findsOneWidget);
    expect(find.text('alpha-model'), findsWidgets);
    expect(find.text('beta-model'), findsOneWidget);
  });
}
