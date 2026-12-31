import 'package:bookkeeping/domain/ledger/services/week_periods.dart';
import 'package:flutter_test/flutter_test.dart';

/// ISO 8601 周数的另一种写法，用作对照：周四所在的年份是周数年份，
/// 第一个周四所在的周是第 1 周。
///
/// 按日历日数天数，不经过 `Duration`：夏令时切换那天不是 24 小时，
/// 用时间差算天数在别的时区会少算一天。
(int, int) _isoReference(DateTime day) {
  final thursday = DateTime(
    day.year,
    day.month,
    day.day + DateTime.thursday - day.weekday,
  );
  var firstThursday = DateTime(thursday.year, 1, 1);
  while (firstThursday.weekday != DateTime.thursday) {
    firstThursday = DateTime(firstThursday.year, 1, firstThursday.day + 1);
  }
  return (thursday.year, _calendarDays(firstThursday, thursday) ~/ 7 + 1);
}

/// 两个日历日之间隔了几天。
int _calendarDays(DateTime from, DateTime to) {
  int dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return dayNumber(to) - dayNumber(from);
}

/// [day] 的下一天（日历日）。
DateTime _nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

void main() {
  group('weekOf', () {
    // 期望值对照 Python 标准库的 isocalendar。
    final cases = [
      // 2026-01-01 是周四，所以 2026 年第 1 周从 2025-12-29 开始。
      (DateTime(2026, 1, 1), 2026, 1, DateTime(2025, 12, 29)),
      (DateTime(2025, 12, 29), 2026, 1, DateTime(2025, 12, 29)),
      (DateTime(2025, 12, 31), 2026, 1, DateTime(2025, 12, 29)),
      (DateTime(2026, 1, 4), 2026, 1, DateTime(2025, 12, 29)),
      (DateTime(2026, 1, 5), 2026, 2, DateTime(2026, 1, 5)),
      (DateTime(2026, 1, 11, 23, 59), 2026, 2, DateTime(2026, 1, 5)),
      (DateTime(2026, 12, 23, 9), 2026, 52, DateTime(2026, 12, 21)),
      // 2026 年有 53 周，最后一周跨到 2027 年。
      (DateTime(2026, 12, 28), 2026, 53, DateTime(2026, 12, 28)),
      (DateTime(2027, 1, 3), 2026, 53, DateTime(2026, 12, 28)),
      (DateTime(2027, 1, 4), 2027, 1, DateTime(2027, 1, 4)),
      // 年初几天属于上一年。
      (DateTime(2020, 12, 31), 2020, 53, DateTime(2020, 12, 28)),
      (DateTime(2021, 1, 1), 2020, 53, DateTime(2020, 12, 28)),
      (DateTime(2021, 1, 3), 2020, 53, DateTime(2020, 12, 28)),
      (DateTime(2021, 1, 4), 2021, 1, DateTime(2021, 1, 4)),
      (DateTime(2016, 1, 1), 2015, 53, DateTime(2015, 12, 28)),
      // 1999-07-01 是周四，在第 26 周。从第 1 周（周一 1999-01-04）到这里
      // 跨了一次夏令时：按时间差算是 174 天 23 小时，会少算成第 25 周。
      (DateTime(1999, 7, 1), 1999, 26, DateTime(1999, 6, 28)),
      (DateTime(1999, 6, 28), 1999, 26, DateTime(1999, 6, 28)),
      (DateTime(1999, 6, 27, 23, 59), 1999, 25, DateTime(1999, 6, 21)),
    ];

    for (final (day, year, week, monday) in cases) {
      test('$day 是 $year 年第 $week 周', () {
        final span = weekOf(day);
        expect(span.year, year);
        expect(span.week, week);
        expect(span.start, monday);
        expect(span.label, '$year年 第$week周');
      });
    }

    test('一周从周一零点到下周一零点', () {
      final span = weekOf(DateTime(2026, 12, 23));
      expect(span.end, DateTime(2026, 12, 28));
      expect(span.contains(DateTime(2026, 12, 21)), isTrue);
      expect(span.contains(DateTime(2026, 12, 27, 23, 59, 59)), isTrue);
      expect(span.contains(DateTime(2026, 12, 28)), isFalse);
      expect(span.contains(DateTime(2026, 12, 20, 23, 59)), isFalse);
    });

    // 1999 到 2031：1999 年春季到秋季之间跨了一次夏令时（上海没有），
    // 在纽约、柏林这些时区跑也能覆盖到「一天不是 24 小时」的情况。
    test('1999 到 2031 每一天都与 ISO 8601 的定义一致', () {
      var maxWeek = <int, int>{};
      for (
        var day = DateTime(1999);
        day.isBefore(DateTime(2032));
        day = _nextDay(day)
      ) {
        final (year, week) = _isoReference(day);
        final span = weekOf(day);
        expect(span.year, year, reason: '$day');
        expect(span.week, week, reason: '$day');
        expect(span.start.weekday, DateTime.monday, reason: '$day');
        // 周一到周日七天都落在同一周里，第八天不属于这一周。
        for (var offset = 0; offset < 7; offset++) {
          final moment = DateTime(
            span.start.year,
            span.start.month,
            span.start.day + offset,
            12,
          );
          expect(weekOf(moment).label, span.label, reason: '$day +$offset');
        }
        final next = weekShifted(span, 1);
        expect(next.start, span.end, reason: '$day');
        expect(weekShifted(next, -1), span, reason: '$day');
        final previous = weekShifted(span, -1);
        expect(previous.end, span.start, reason: '$day');
        expect(weekShifted(previous, 1), span, reason: '$day');
        maxWeek[year] = week > (maxWeek[year] ?? 0) ? week : maxWeek[year]!;
      }
      // 每一年的周数与逐日对照得到的最大周数一致。
      expect(
        [for (var year = 1999; year <= 2031; year++) weeksInYear(year)],
        [for (var year = 1999; year <= 2031; year++) maxWeek[year]],
      );
      for (final entry in maxWeek.entries) {
        expect(weekOfYear(entry.key, entry.value).week, entry.value);
      }
    });
  });

  test('weekOfYear 从第 1 周的周一往后数', () {
    expect(weekOfYear(2026, 1).start, DateTime(2025, 12, 29));
    expect(weekOfYear(2026, 2).start, DateTime(2026, 1, 5));
    expect(weekOfYear(2026, 53).start, DateTime(2026, 12, 28));
    expect(weekOfYear(2026, 53).label, '2026年 第53周');
  });

  test('weeksInYear 是 52 或 53', () {
    expect(weeksInYear(2025), 52);
    expect(weeksInYear(2026), 53);
    expect(weeksInYear(2020), 53);
    expect(weeksInYear(2021), 52);
  });

  group('selectable weeks', () {
    // 可选范围没有写死的下限：最早能选的周由第一笔账决定，由调用方传进来。
    final earliest = weekOf(DateTime(2019, 12, 31));
    final today = DateTime(2026, 12, 30, 9);

    setUp(() {
      // 2020 年第 1 周的周一是 2019-12-30（对照 Python 的 isocalendar）。
      expect(earliest, weekOfYear(2020, 1));
    });

    test('今年只列到本周为止', () {
      expect(selectableWeeksIn(2026, earliest: earliest, today: today), 53);
      // 本周（第 53 周）已经开始了，所以能选。
      expect(currentWeek(today), weekOfYear(2026, 53));
    });

    test('已经过去的年份列出全年', () {
      expect(selectableWeeksIn(2025, earliest: earliest, today: today), 52);
      expect(selectableWeeksIn(2020, earliest: earliest, today: today), 53);
      // 年初的几天可能还属于上一年的最后一周，那一年同样是整年可选。
      expect(
        selectableWeeksIn(
          2026,
          earliest: earliest,
          today: DateTime(2027, 1, 1),
        ),
        53,
      );
    });

    test('还没开始的年份一周都列不出来', () {
      expect(selectableWeeksIn(2027, earliest: earliest, today: today), 0);
      // 2027-01-03 还在 2026 年第 53 周里。
      expect(
        selectableWeeksIn(
          2027,
          earliest: earliest,
          today: DateTime(2027, 1, 3),
        ),
        0,
      );
      expect(
        selectableWeeksIn(
          2027,
          earliest: earliest,
          today: DateTime(2027, 1, 4),
        ),
        1,
      );
    });

    test('第一笔账之前的年份一周都不列', () {
      expect(selectableWeeksIn(2019, earliest: earliest, today: today), 0);
      expect(selectableWeeksIn(2015, earliest: earliest, today: today), 0);
      // 下限那一周所在的年份照常列。
      expect(selectableWeeksIn(2020, earliest: earliest, today: today), 53);
    });

    test('下限可以是任何一年，跟随第一笔账', () {
      // 1999-07-01 在 1999 年第 26 周（周一是 1999-06-28）。
      final ancient = weekOf(DateTime(1999, 7, 1));
      expect(ancient.year, 1999);
      expect(ancient.week, 26);
      // 下限那一年：从下限那一周到年底，52 - 26 + 1 = 27 周。
      expect(selectableWeeksIn(1999, earliest: ancient, today: today), 27);
      // 更早的年份一周都没有。
      expect(selectableWeeksIn(1998, earliest: ancient, today: today), 0);
      // 中间的年份是整年。
      expect(
        selectableWeeksIn(2019, earliest: ancient, today: today),
        weeksInYear(2019),
      );
    });

    test('只有今年有账时，从第一笔账那一周数到本周', () {
      // 2026-10-05 是周一，在 2026 年第 41 周。
      final recent = weekOf(DateTime(2026, 10, 5));
      expect(recent.year, 2026);
      expect(recent.week, 41);
      expect(
        selectableWeeksIn(2026, earliest: recent, today: today),
        53 - 41 + 1,
      );
      expect(selectableWeeksIn(2025, earliest: recent, today: today), 0);
    });

    test('下限落在跨年那一周时，两年都有可选的周', () {
      // 2021-01-01 属于 2020 年第 53 周（周一是 2020-12-28）。
      final newYearEve = weekOf(DateTime(2021, 1, 1));
      expect(newYearEve, weekOfYear(2020, 53));
      expect(selectableWeeksIn(2020, earliest: newYearEve, today: today), 1);
      expect(
        selectableWeeksIn(2021, earliest: newYearEve, today: today),
        weeksInYear(2021),
      );
    });

    test('比下限更早的周夹到下限', () {
      // 2019-12-29 属于 2019 年第 52 周，在可选范围之外。
      expect(
        clampSelectableWeek(
          weekOf(DateTime(2019, 12, 29)),
          earliest: earliest,
          today: today,
        ),
        earliest,
      );
      // 下限那一周本身不用夹。
      expect(
        clampSelectableWeek(
          weekOf(DateTime(2020, 1, 1)),
          earliest: earliest,
          today: today,
        ),
        earliest,
      );
    });

    test('比本周更晚的周夹到本周', () {
      expect(
        clampSelectableWeek(
          weekOfYear(2026, 53),
          earliest: earliest,
          today: today,
        ),
        weekOfYear(2026, 53),
      );
      // 2027 年第 1 周还没开始。
      expect(
        clampSelectableWeek(
          weekOfYear(2027, 1),
          earliest: earliest,
          today: today,
        ),
        weekOfYear(2026, 53),
      );
      expect(
        clampSelectableWeek(
          weekOfYear(2030, 20),
          earliest: earliest,
          today: today,
        ),
        weekOfYear(2026, 53),
      );
    });

    test('可选范围内的周原样返回', () {
      final week = weekOfYear(2023, 20);
      expect(clampSelectableWeek(week, earliest: earliest, today: today), week);
    });

    test('今天在下限那一周时，范围只有这一周', () {
      // 2020-01-01 属于 2020 年第 1 周。
      final day = DateTime(2020, 1, 1, 9);
      expect(currentWeek(day), earliest);
      expect(
        clampSelectableWeek(
          weekOfYear(2020, 5),
          earliest: earliest,
          today: day,
        ),
        earliest,
      );
      expect(selectableWeeksIn(2020, earliest: earliest, today: day), 1);
    });

    test('今天在一年的最开始时，本周可能属于上一年', () {
      // 2027-01-01 属于 2026 年第 53 周。
      final newYear = DateTime(2027, 1, 1, 9);
      expect(currentWeek(newYear), weekOfYear(2026, 53));
      expect(
        clampSelectableWeek(
          weekOfYear(2027, 5),
          earliest: earliest,
          today: newYear,
        ),
        weekOfYear(2026, 53),
      );
    });
  });

  group('neighbourWeek', () {
    final earliest = weekOf(DateTime(1999, 7, 1)); // 1999 年第 26 周
    final today = DateTime(2026, 12, 23, 9); // 2026 年第 52 周

    test('往前往后都按周走，跨年时落到相邻年份', () {
      expect(
        neighbourWeek(
          weekOfYear(2026, 2),
          -1,
          earliest: earliest,
          today: today,
        ),
        weekOfYear(2026, 1),
      );
      expect(
        neighbourWeek(
          weekOfYear(2024, 1),
          -1,
          earliest: earliest,
          today: today,
        ),
        weekOfYear(2023, 52),
      );
      expect(
        neighbourWeek(weekOfYear(2026, 1), 1, earliest: earliest, today: today),
        weekOfYear(2026, 2),
      );
    });

    test('本周之后没有下一周', () {
      expect(
        neighbourWeek(
          weekOfYear(2026, 52),
          1,
          earliest: earliest,
          today: today,
        ),
        isNull,
      );
    });

    test('第一笔账那一周之前没有上一周', () {
      expect(
        neighbourWeek(
          weekOfYear(1999, 26),
          -1,
          earliest: earliest,
          today: today,
        ),
        isNull,
      );
      // 从第一笔账那一周往后走是允许的。
      expect(
        neighbourWeek(
          weekOfYear(1999, 26),
          1,
          earliest: earliest,
          today: today,
        ),
        weekOfYear(1999, 27),
      );
    });
  });

  group('selectableWeeks', () {
    final earliest = weekOf(DateTime(1999, 7, 1));
    final today = DateTime(2026, 12, 30, 9);

    test('按时间正序列出一年里可选的周', () {
      final weeks = selectableWeeks(2024, earliest: earliest, today: today);
      expect(weeks.length, 52);
      expect(weeks.first, weekOfYear(2024, 1));
      expect(weeks.last, weekOfYear(2024, 52));
    });

    test('今年只到本周，还没到的周不出现', () {
      final weeks = selectableWeeks(2026, earliest: earliest, today: today);
      expect(weeks.length, 53);
      expect(weeks.last, weekOfYear(2026, 53));
      final earlier = selectableWeeks(
        2026,
        earliest: earliest,
        today: DateTime(2026, 12, 23, 9),
      );
      expect(earlier.length, 52);
      expect(earlier.last, weekOfYear(2026, 52));
    });

    test('第一笔账所在的年份，从那一周开始', () {
      final weeks = selectableWeeks(1999, earliest: earliest, today: today);
      expect(weeks.first, weekOfYear(1999, 26));
      expect(weeks.last, weekOfYear(1999, 52));
      expect(weeks.length, 27);
    });

    test('没有可选周数的年份是空列表', () {
      expect(selectableWeeks(1998, earliest: earliest, today: today), isEmpty);
      expect(selectableWeeks(2027, earliest: earliest, today: today), isEmpty);
    });
  });
}
