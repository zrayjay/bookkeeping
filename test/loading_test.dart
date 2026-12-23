import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/app_overlays.dart';
import 'package:bookkeeping/core/widgets/empty/app_empty.dart';
import 'package:bookkeeping/core/widgets/error/app_error.dart';
import 'package:bookkeeping/core/widgets/loading/button_loading.dart';
import 'package:bookkeeping/core/widgets/loading/inline_loading.dart';
import 'package:bookkeeping/core/widgets/loading/page_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('loading button keeps size and blocks repeat taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppButton(
            label: '保存',
            filled: true,
            loading: true,
            onPressed: () => taps++,
          ),
        ),
      ),
    );

    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text('保存'), findsNothing);
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    expect(taps, 0);
    expect(tester.getSize(find.byType(AppButton)).height, 52);
  });

  testWidgets('empty and error states stay distinct', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: AppEmpty(
            icon: Icons.inbox_outlined,
            title: '暂无数据',
            message: '这里还没有内容。',
          ),
        ),
      ),
    );
    expect(find.text('暂无数据'), findsOneWidget);
    expect(find.text('加载失败'), findsNothing);

    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: AppError(
            message: '网络异常',
            onRetry: () => retried = true,
          ),
        ),
      ),
    );
    expect(find.text('加载失败'), findsOneWidget);
    expect(find.text('网络异常'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(retried, isTrue);
  });

  testWidgets('page skeleton keeps layout without default spinner', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(child: HomePageSkeleton()),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(HomeHeroSkeleton), findsOneWidget);
  });

  testWidgets('confirm dialog shows button loading during async confirm', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showAppConfirmDialog(
                context: context,
                title: '删除这笔账？',
                confirmLabel: '删除',
                destructive: true,
                onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 300)),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pump();
    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text('删除这笔账？'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpAndSettle();
    expect(find.text('删除这笔账？'), findsNothing);
  });
}
