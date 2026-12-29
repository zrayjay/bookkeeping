import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/ports/model_catalog.dart';
import 'package:bookkeeping/features/settings/model_settings_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalog implements ModelCatalog {
  int calls = 0;
  String lastApiKey = '';

  @override
  Future<Result<List<String>>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    calls += 1;
    lastApiKey = apiKey;
    return const Success(['alpha-model', 'beta-model']);
  }
}

void main() {
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.dragUntilVisible(finder, find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
  }

  Future<void> pumpSettings(
    WidgetTester tester, {
    InMemoryModelSettingsStore? store,
    InMemoryModelCatalogCache? cache,
    ModelCatalog? catalog,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelSettingsStoreProvider.overrideWithValue(store ?? InMemoryModelSettingsStore()),
          modelCatalogCacheProvider.overrideWithValue(cache ?? InMemoryModelCatalogCache()),
          modelCatalogProvider.overrideWithValue(catalog ?? _FakeCatalog()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ModelSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('vendor chips keep size and fetched models default to the first dropdown item', (tester) async {
    await pumpSettings(tester);

    final openai = tester.getSize(find.widgetWithText(ChoiceChip, 'OpenAI'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'DeepSeek'));
    await tester.pumpAndSettle();
    final deepseek = tester.getSize(find.widgetWithText(ChoiceChip, 'DeepSeek'));
    final openaiAfter = tester.getSize(find.widgetWithText(ChoiceChip, 'OpenAI'));
    expect(openaiAfter, openai);
    expect(deepseek.width, greaterThan(0));

    expect(find.widgetWithText(TextField, '接口地址'), findsNothing);
    expect(find.textContaining('接口：'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '通义千问'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '接口地址'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, '自定义'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '接口地址'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'DeepSeek'));
    await tester.pumpAndSettle();
    await reveal(tester, find.widgetWithText(TextField, 'API Key'));
    await tester.enterText(find.widgetWithText(TextField, 'API Key'), 'sk-test');
    await reveal(tester, find.text('获取模型'));
    await tester.tap(find.text('获取模型'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('alpha-model'));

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

    await pumpSettings(
      tester,
      store: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
          apiKey: 'test-key',
          model: 'glm-5.4',
          vendorId: 'zhipu_coding',
        ),
      ),
      cache: cache,
      catalog: catalog,
    );

    expect(catalog.calls, 0);
    await reveal(tester, find.text('glm-5.4'));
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

    await pumpSettings(
      tester,
      store: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://open.bigmodel.cn/api/coding/paas/v4',
          apiKey: 'test-key',
          model: 'glm-5.4',
          vendorId: 'zhipu_coding',
        ),
      ),
      cache: cache,
      catalog: catalog,
    );

    expect(find.byTooltip('更多'), findsNothing);
    await reveal(tester, find.text('清除模型缓存'));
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
    await reveal(tester, find.text('glm-5.4'));
    expect(find.text('glm-5.4'), findsOneWidget);
    expect(catalog.calls, 0);

    await tester.tap(find.text('glm-5.4'));
    await tester.pumpAndSettle();
    expect(catalog.calls, 1);
    expect(find.text('选择模型'), findsOneWidget);
    expect(find.text('alpha-model'), findsWidgets);
    expect(find.text('beta-model'), findsOneWidget);
  });

  testWidgets('saving with an api key fetches a model and enables recognition', (tester) async {
    final catalog = _FakeCatalog();
    final store = InMemoryModelSettingsStore();
    await pumpSettings(tester, store: store, catalog: catalog);

    await reveal(tester, find.widgetWithText(TextField, 'API Key'));
    await tester.enterText(find.widgetWithText(TextField, 'API Key'), 'sk-save');
    await tester.pumpAndSettle();
    expect(find.text('保存并开启'), findsOneWidget);

    await tester.tap(find.text('保存并开启'));
    await tester.pumpAndSettle();

    final saved = await store.load();
    expect(catalog.calls, greaterThan(0));
    expect(saved.enabled, isTrue);
    expect(saved.apiKey, 'sk-save');
    expect(saved.model, 'alpha-model');
  });

  testWidgets('pasting an api key fills the field and fetches models', (tester) async {
    final catalog = _FakeCatalog();
    await pumpSettings(tester, catalog: catalog);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'sk-paste'};
      }
      if (call.method == 'Clipboard.setData') {
        return null;
      }
      return null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await reveal(tester, find.byTooltip('粘贴'));
    await tester.tap(find.byTooltip('粘贴'));
    await tester.pumpAndSettle();

    expect(catalog.lastApiKey, 'sk-paste');
    await reveal(tester, find.text('alpha-model'));
    expect(find.text('alpha-model'), findsOneWidget);
    expect(find.text('保存并开启'), findsOneWidget);

    await tester.tap(find.byTooltip('显示'));
    await tester.pumpAndSettle();
    expect(find.text('sk-paste'), findsOneWidget);
  });
}
