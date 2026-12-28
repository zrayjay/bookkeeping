import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/glass_segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('glass segmented tabs use the home tab selected colors', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return GlassSegmentedTabs(
                labels: const ['支出', '收入', '转账'],
                selectedIndex: selected,
                onSelect: (index) => setState(() => selected = index),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('glass-segmented-lens')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('glass-segmented-lens')),
        matching: find.byType(ClipRSuperellipse),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('glass-segmented-lens')),
        matching: find.byType(ClipOval),
      ),
      findsNothing,
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('支出'))).style.color,
      AppTheme.primary,
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('收入'))).style.color,
      const Color(0xFF8B93A1),
    );

    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(
      DefaultTextStyle.of(tester.element(find.text('收入'))).style.color,
      AppTheme.primary,
    );
  });
}
