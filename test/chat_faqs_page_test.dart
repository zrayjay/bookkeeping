import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/features/chat/chat_faqs_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpFaqs(WidgetTester tester, InMemoryChatFaqStore store) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatFaqStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ChatFaqsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tapping a question opens the editor without an action sheet', (tester) async {
    final store = InMemoryChatFaqStore();
    await pumpFaqs(tester, store);

    expect(find.byTooltip('新增问题'), findsNothing);
    expect(find.byTooltip('更多'), findsNothing);
    await tester.tap(find.text('这个月花了多少'));
    await tester.pumpAndSettle();
    expect(find.text('修改'), findsNothing);
    expect(find.text('修改常见问题'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '这个月餐饮花了多少');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('这个月餐饮花了多少'), findsOneWidget);
    expect((await store.load()).any((item) => item.text == '这个月餐饮花了多少'), isTrue);
  });

  testWidgets('deletes a question from the minus button without an action sheet', (tester) async {
    final store = InMemoryChatFaqStore();
    await pumpFaqs(tester, store);

    final delete = find.descendant(
      of: find.ancestor(of: find.text('这个月花了多少'), matching: find.byType(Row)),
      matching: find.byTooltip('删除常见问题'),
    );
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('删除这条常见问题？'), findsOneWidget);
    expect(find.text('修改'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('这个月花了多少'), findsNothing);
    expect((await store.load()).any((item) => item.text == '这个月花了多少'), isFalse);
  });

  testWidgets('swipes left to reveal delete without opening an action sheet', (tester) async {
    final store = InMemoryChatFaqStore();
    await pumpFaqs(tester, store);

    await tester.drag(find.text('这个月花了多少'), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('修改'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除这条常见问题？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('这个月花了多少'), findsOneWidget);
  });
}
