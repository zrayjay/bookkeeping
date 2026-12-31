import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/app/widgets/app_overlays.dart';
import 'package:bookkeeping/app/widgets/app_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void _noop() {}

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

  testWidgets('date range picker sheet edits start and end in one overlay', (
    tester,
  ) async {
    final today = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showDateRangePickerSheet(
                context,
                from: DateTime(today.year, today.month, 1),
                to: DateTime(today.year, today.month, today.day),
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
    expect(find.text('选择日期范围'), findsOneWidget);
    expect(find.text('开始'), findsOneWidget);
    expect(find.text('结束'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);
    expect(find.byType(DatePickerDialog), findsNothing);
    await tester.tap(find.text('结束'));
    await tester.pumpAndSettle();
    expect(find.text('${today.day}'), findsWidgets);
  });

  testWidgets('overlay buttons keep long labels on one line', (tester) async {
    tester.view.physicalSize = const Size(960, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: AppOverlayButton(
                    label: '确认入账',
                    filled: true,
                    compact: true,
                    onPressed: _noop,
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: AppOverlayButton(
                    label: '清除模型缓存',
                    compact: true,
                    onPressed: _noop,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final confirm = tester.renderObject<RenderParagraph>(find.text('确认入账'));
    final clear = tester.renderObject<RenderParagraph>(find.text('清除模型缓存'));
    expect(confirm.size.height, lessThan(22));
    expect(clear.size.height, lessThan(22));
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

  testWidgets('date picker sheet can reach years before 2020', (tester) async {
    final today = DateTime(2026, 12, 23);
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showDatePickerSheet(
                context,
                current: today,
                firstDate: pickerFirstDate,
                lastDate: today,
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

    // 年份滚轮是最左边那个，itemExtent 42：一格一年。一路拖到顶就是起始年份。
    final yearWheel = find.byType(ListWheelScrollView).first;
    await tester.drag(yearWheel, const Offset(0, 42.0 * 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    // 日期没有写死的下限：能选到比 2020 早很多年的日期。
    expect(picked, isNotNull);
    expect(picked!.year, kPickerFirstYear);
    expect(picked!.year, lessThan(2020));
  });

  // 年份列表只列有账目的年份，不一定连续。选中的年份必须出现在滚轮上：
  // 否则滚轮停在别的年份，点「确定」得到的却还是原来的年份。
  final now = DateTime(2026, 12, 23);
  const screen = Size(390, 2600); // 够高，弹层里的年份不会被裁掉
  final yearWheel = find.byType(ListWheelScrollView).first;
  final yearTexts = find.descendant(of: yearWheel, matching: find.byType(Text));

  /// 年份滚轮上显示的年份，从上到下。
  List<String> shownYears(WidgetTester tester) => tester
      .widgetList<Text>(yearTexts)
      .map((text) => text.data!)
      .where((text) => text.length == 4)
      .toList();

  /// 年份滚轮上高亮（22 号字）的年份：现在停在哪一年。
  String highlightedYear(WidgetTester tester) => tester
      .widgetList<Text>(yearTexts)
      .singleWhere((text) => text.style?.fontSize == 22)
      .data!;

  /// 弹层关闭后拿到的月份。
  DateTime? picked;

  /// 点「确定」关闭弹层，返回它给出的月份。
  Future<DateTime?> confirm(WidgetTester tester) async {
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('选择月份'), findsNothing);
    return picked;
  }

  /// 打开月份选择器，停在[当前月份][current]上（比本月晚的话是本月）。
  Future<void> openMonthPicker(
    WidgetTester tester, {
    required DateTime current,
    required List<int> years,
  }) async {
    picked = null;
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showMonthPickerSheet(
                context,
                current,
                years: years,
                now: now,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('选择月份'), findsOneWidget);
    // 打开时滚轮停在选中的年份上（比本月晚的月份已经夹回本月）。
    final month = clampSelectableMonth(current, now: now);
    expect(highlightedYear(tester), '${month.year}');
  }

  testWidgets('month picker lists a selected year missing from the years', (
    tester,
  ) async {
    // 账目只有 2026 和 2024 年，选中的却是 2025 年 3 月。
    final ledgerYears = <int>[2026, 2024];
    await openMonthPicker(
      tester,
      current: DateTime(2025, 3),
      years: ledgerYears,
    );
    // 没有账目的 2025 年被补了进来，顺序仍然是从新到旧。
    expect(shownYears(tester), ['2026', '2025', '2024']);
    // 直接点「确定」拿到的就是 2025 年 3 月，不是滚轮碰巧停到的别的年份。
    expect(await confirm(tester), DateTime(2025, 3));
    // 调用方给的列表没有被改动。
    expect(ledgerYears, [2026, 2024]);
  });

  testWidgets('month picker opens with an empty year list', (tester) async {
    // 空账本：调用方给了空列表，弹层照常打开，只列今年。
    await openMonthPicker(tester, current: DateTime(2026, 5), years: const []);
    expect(shownYears(tester), ['2026']);
    expect(await confirm(tester), DateTime(2026, 5));
  });

  testWidgets('month picker opens on a future month, clamped to this month', (
    tester,
  ) async {
    // 当前月份比本月还晚（时钟往回拨之后）：回到本月，而不是停在不存在的月份。
    await openMonthPicker(
      tester,
      current: DateTime(2027, 4),
      years: const [2026],
    );
    expect(highlightedYear(tester), '2026');
    expect(await confirm(tester), DateTime(2026, 12));
  });
}
