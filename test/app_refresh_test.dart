import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/widgets/loading/app_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pull to refresh shows branded states and keeps list data', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppRefresh(
            onRefresh: () async {
              refreshed += 1;
              await Future<void>.delayed(const Duration(milliseconds: 40));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 80, child: Text('面馆')),
                SizedBox(height: 80, child: Text('红包')),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.text('面馆'), findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(find.text('面馆')));
    await gesture.moveBy(const Offset(0, 48));
    await tester.pump();
    expect(find.text('下拉刷新'), findsOneWidget);

    await gesture.moveBy(const Offset(0, 80));
    await tester.pump();
    expect(find.text('释放立即刷新'), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(find.text('正在更新数据…'), findsOneWidget);
    expect(find.text('面馆'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 320));
    expect(find.text('更新成功'), findsOneWidget);
    expect(refreshed, 1);

    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.text('更新成功'), findsNothing);
    expect(find.text('面馆'), findsOneWidget);
  });

  testWidgets('failed refresh shows retry hint and ends loading', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppRefresh(
            onRefresh: () async {
              throw Exception('offline');
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 120, child: Text('面馆')),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.fling(find.text('面馆'), const Offset(0, 300), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.text('更新失败，请重试'), findsOneWidget);
    expect(find.text('正在更新数据…'), findsNothing);
    expect(find.text('面馆'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();
    expect(find.text('更新失败，请重试'), findsNothing);
  });
}
