import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/app_overlays.dart';
import 'package:bookkeeping/app/widgets/app_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('confirm dialog uses shared overlay actions', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showAppConfirmDialog(
                context: context,
                title: '删除这笔账？',
                message: 'lunch  ¥8.80',
                confirmLabel: '删除',
                destructive: true,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('删除这笔账？'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
  });

  testWidgets('month picker sheet shows numeric months', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMonthPickerSheet(context, DateTime.now()),
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('选择月份'), findsOneWidget);
    expect(find.text('${DateTime.now().month}'), findsWidgets);
    expect(find.text('十二月'), findsNothing);
    expect(find.text('${DateTime.now().year + 1}'), findsNothing);
  });

  testWidgets('date picker sheet uses shared overlay and hides future days', (
    tester,
  ) async {
    final today = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showDatePickerSheet(
                context,
                current: today,
                firstDate: DateTime(2020),
                lastDate: DateTime(today.year, today.month, today.day),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('选择日期'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(find.text('${today.day}'), findsWidgets);
  });

  testWidgets('action sheet and dialog adapt to dark theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showAppActionSheet<int>(
                context: context,
                title: '选择年份',
                items: const [
                  AppActionSheetItem(
                    value: 2026,
                    label: '2026',
                    selected: true,
                  ),
                  AppActionSheetItem(value: 2025, label: '2025'),
                ],
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('选择年份'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
  });
}
