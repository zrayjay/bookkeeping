import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/domain/capture/ports/model_catalog.dart';
import 'package:bookkeeping/features/settings/model_settings_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalog implements ModelCatalog {
  @override
  Future<Result<List<String>>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    return const Success(['alpha-model', 'beta-model']);
  }
}

void main() {
  testWidgets('vendor chips keep size and fetched models default to the first dropdown item', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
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
}
