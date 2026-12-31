import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/app_overlays.dart';
import 'package:bookkeeping/app/widgets/app_widgets.dart';
import 'package:bookkeeping/domain/ledger/services/week_periods.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 弹层关闭后拿到的结果。
class _Result {
  WeekPickerSelection? value;
}

/// 几种真实屏幕（逻辑尺寸见各自的名字）：竖屏手机、很矮的横屏和分屏、
/// 小屏手机、小屏上的大字号。
const _screens = <(String, Size, double, double, double)>[
  // 名字，物理尺寸，像素比，底部安全区，字号倍数
  ('iPhone 15', Size(1179, 2556), 3.0, 34, 1),
  ('Pixel 8', Size(1080, 2400), 2.625, 24, 1),
  ('320x480 的小屏手机', Size(320, 480), 1, 0, 1),
  ('320x568 的小屏手机', Size(320, 568), 1, 0, 1),
  ('横屏手机', Size(2556, 1179), 3.0, 21, 1),
  ('分屏（半屏高）', Size(1080, 1200), 3.0, 24, 1),
  ('小屏上的 1.3 倍字号', Size(320, 568), 1, 0, 1.3),
];

void main() {
  final day = DateTime(2026, 12, 23, 9); // 周三，2026 年第 52 周
  final earliest = weekOf(DateTime(1999, 7, 1)); // 1999 年第 26 周

  /// 可选的年份：有账的年份加上今年，从新到旧。
  const years = [2026, 2024, 1999];

  Future<_Result> open(
    WidgetTester tester, {
    WeekSpan? selected,
    List<int>? yearsOverride,
    WeekSpan? earliestOverride,
    Size size = const Size(390, 2600),
    double ratio = 1,
    double safeBottom = 0,
    double textScale = 1,
  }) async {
    final result = _Result();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    tester.view.padding = FakeViewPadding(bottom: safeBottom * ratio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result.value = await showWeekPickerSheet(
                context,
                selected: selected,
                years: yearsOverride ?? years,
                earliest: earliestOverride ?? earliest,
                now: day,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  Finder cell(int year, int week) =>
      find.byKey(ValueKey<String>('week-$year-$week'));

  bool arrowEnabled(WidgetTester tester, String key) =>
      tester.widget<IconButton>(find.byKey(ValueKey<String>(key))).onPressed !=
      null;

  testWidgets('lists the weeks of a year in a grid, open on the latest', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('选择周'), findsOneWidget);
    // 没选具体的周时停在今年。
    expect(find.text('2026年'), findsOneWidget);
    // 打开时停在最近的可选周：本周是第 52 周，还没到的第 53 周不出现。
    expect(cell(2026, 52).hitTestable(), findsOneWidget);
    expect(cell(2026, 53), findsNothing);
    // 最早的周在网格顶部，要往上滚才看得到。
    expect(cell(2026, 1), findsNothing);
    await tester.drag(
      find.byKey(const ValueKey<String>('week-grid')),
      const Offset(0, 20000),
    );
    await tester.pumpAndSettle();
    expect(cell(2026, 1).hitTestable(), findsOneWidget);
    // 每一格写着周数和周一到周日的日期：第 1 周从 2025-12-29 开始，
    // 第 2 周是 1/5–1/11。
    expect(
      find.descendant(of: cell(2026, 1), matching: find.text('第1周')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell(2026, 1), matching: find.text('12/29–1/4')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell(2026, 2), matching: find.text('1/5–1/11')),
      findsOneWidget,
    );
    // 近 7 天的入口留在顶部。
    expect(find.text('近7天'), findsOneWidget);
  });

  testWidgets('tapping a week picks it and closes the sheet', (tester) async {
    final result = await open(tester);
    await tester.tap(cell(2026, 52));
    await tester.pumpAndSettle();

    expect(find.text('选择周'), findsNothing);
    expect(result.value?.week, weekOfYear(2026, 52));
    expect(result.value?.recent, isFalse);
  });

  testWidgets('the recent seven days entry returns without a week', (
    tester,
  ) async {
    final result = await open(tester, selected: weekOfYear(2026, 2));
    await tester.tap(find.text('近7天'));
    await tester.pumpAndSettle();

    expect(result.value?.recent, isTrue);
    expect(result.value?.week, isNull);
  });

  testWidgets('year arrows step over years that have no bills', (tester) async {
    await open(tester);

    // 今年不能再往后。
    expect(arrowEnabled(tester, 'week-year-next'), isFalse);
    // 往前跳过没有账的 2025，到 2024。
    await tester.tap(find.byKey(const ValueKey<String>('week-year-prev')));
    await tester.pumpAndSettle();
    expect(find.text('2024年'), findsOneWidget);
    expect(find.text('2026年'), findsNothing);
    // 2024 整年都能选：打开时在最后一周（第 52 周）。
    expect(cell(2024, 52).hitTestable(), findsOneWidget);
    expect(cell(2024, 53), findsNothing);

    // 再往前是第一笔账所在的 1999。
    await tester.tap(find.byKey(const ValueKey<String>('week-year-prev')));
    await tester.pumpAndSettle();
    expect(find.text('1999年'), findsOneWidget);
    // 打开时在最后一周（第 52 周）；更早的周要往上滚。
    expect(cell(1999, 52).hitTestable(), findsOneWidget);
    expect(arrowEnabled(tester, 'week-year-prev'), isFalse);

    // 从第一笔账那一周（第 26 周）开始，更早的周不出现。
    await tester.drag(
      find.byKey(const ValueKey<String>('week-grid')),
      const Offset(0, 20000),
    );
    await tester.pumpAndSettle();
    expect(cell(1999, 25), findsNothing);
    expect(cell(1999, 26).hitTestable(), findsOneWidget);
    expect(
      find.descendant(of: cell(1999, 26), matching: find.text('6/28–7/4')),
      findsOneWidget,
    );

    // 往回走同样跳过没有账的年份。
    await tester.tap(find.byKey(const ValueKey<String>('week-year-next')));
    await tester.pumpAndSettle();
    expect(find.text('2024年'), findsOneWidget);
    expect(arrowEnabled(tester, 'week-year-next'), isTrue);
  });

  testWidgets('opens on the year of the selected week and marks it', (
    tester,
  ) async {
    await open(tester, selected: weekOfYear(2024, 50));
    expect(find.text('2024年'), findsOneWidget);
    expect(find.text('2026年'), findsNothing);

    Color tileColor(int week) => tester
        .widget<Material>(
          find
              .descendant(of: cell(2024, week), matching: find.byType(Material))
              .first,
        )
        .color!;
    expect(tileColor(50), isNot(tileColor(51)));
  });

  testWidgets('dismissing returns nothing', (tester) async {
    final result = await open(tester);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('选择周'), findsNothing);
    expect(result.value, isNull);
  });

  testWidgets('the sheet is only as tall as the weeks it lists', (
    tester,
  ) async {
    // iPhone 15 的逻辑尺寸。
    const size = Size(1179, 2556);
    const ratio = 3.0;
    double sheetHeight() =>
        tester.getSize(find.byType(AppSheetScaffold)).height;

    // 全年都能选：52 周分 3 列是 18 行，网格要能滚，弹层比较高。
    await open(tester, size: size, ratio: ratio, yearsOverride: const [2026]);
    final full = sheetHeight();
    expect(full, greaterThan(400));

    // 只有最近两周能选（第一笔账在第 51 周）：弹层跟着变矮。
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await open(
      tester,
      size: size,
      ratio: ratio,
      yearsOverride: const [2026],
      earliestOverride: weekOfYear(2026, 51),
    );
    final short = sheetHeight();
    expect(short, lessThan(full - 200));
    // 最后一格下面不留大片空白。
    final lastCell = tester.getRect(cell(2026, 52));
    final sheet = tester.getRect(find.byType(AppSheetScaffold));
    expect(sheet.bottom - lastCell.bottom, lessThan(40));
  });

  testWidgets('the grid scrolls when a year has many weeks', (tester) async {
    // iPhone 15 的逻辑尺寸。
    await open(
      tester,
      size: const Size(1179, 2556),
      ratio: 3,
      yearsOverride: const [2026],
    );
    final grid = find.byKey(const ValueKey<String>('week-grid'));
    expect(grid, findsOneWidget);
    // 弹层不超出屏幕。
    final sheet = tester.getRect(find.byType(AppSheetScaffold));
    expect(sheet.bottom, lessThanOrEqualTo(852));
    expect(sheet.top, greaterThan(0));
    // 打开时停在最近的周；最早的周要往上滚才出现。
    expect(cell(2026, 52).hitTestable(), findsOneWidget);
    expect(cell(2026, 1), findsNothing);
    await tester.drag(grid, const Offset(0, 20000));
    await tester.pumpAndSettle();
    expect(cell(2026, 1).hitTestable(), findsOneWidget);
    expect(cell(2026, 52), findsNothing);
  });

  // 很矮的窗口（横屏、分屏）放不下 4 行周网格：网格收缩、在剩下的空间里
  // 滚，弹层不溢出，最近的一周照样点得到。
  for (final (name, size, ratio, safeBottom, textScale) in _screens) {
    testWidgets('整年的周都放得下屏幕：$name', (tester) async {
      await open(
        tester,
        yearsOverride: const [2026],
        size: size,
        ratio: ratio,
        safeBottom: safeBottom,
        textScale: textScale,
      );

      // 不溢出：溢出会以布局异常的形式抛出来。
      expect(tester.takeException(), isNull);
      final sheet = tester.getRect(find.byType(AppSheetScaffold));
      expect(sheet.top, greaterThanOrEqualTo(0));
      expect(sheet.bottom, lessThanOrEqualTo(size.height / ratio));

      // 打开时停在最近的一周，这一周完整地露在网格里、点得到。
      final grid = tester.getRect(
        find.byKey(const ValueKey<String>('week-grid')),
      );
      final latest = tester.getRect(cell(2026, 52));
      expect(latest.bottom, lessThanOrEqualTo(grid.bottom + 0.5));
      expect(cell(2026, 52).hitTestable(), findsOneWidget);

      // 4 行网格的高：每格 62，行距 6，底部内边距 4。
      const fourRows = 62 * 4 + 6 * 3 + 4;
      // 很矮时网格确实被压缩过（放不下 4 行）；正常手机上仍是完整的 4 行。
      if (size.height / ratio < 500) {
        expect(grid.height, lessThan(fourRows));
      } else {
        expect(grid.height, closeTo(fourRows, 0.5));
      }
    });
  }

  testWidgets('很矮的窗口里往上滚能选到第一周', (tester) async {
    await open(
      tester,
      yearsOverride: const [2026],
      size: const Size(1080, 1200),
      ratio: 3,
      safeBottom: 24,
    );
    final grid = find.byKey(const ValueKey<String>('week-grid'));

    // 打开时停在最近的一周，第一周还没滚进来。
    expect(cell(2026, 1).hitTestable(), findsNothing);
    await tester.drag(grid, const Offset(0, 20000));
    await tester.pumpAndSettle();
    expect(cell(2026, 1).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(cell(2026, 1));
    await tester.pumpAndSettle();
    expect(find.text('选择周'), findsNothing);
  });
}
