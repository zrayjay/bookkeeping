/// 一周从周一到周日，周数沿用 ISO 8601：含当年第一个周四的那周是第 1 周。
///
/// 2026-01-01 是周四，所以 2026 年第 1 周从 2025-12-29（周一）开始。
class WeekSpan {
  const WeekSpan({required this.year, required this.week, required this.start});

  /// 这个周数所属的年份（周一可能落在上一年 12 月）。
  final int year;

  /// 周数，从 1 开始。
  final int week;

  /// 周一零点。
  final DateTime start;

  /// 下周一零点。
  DateTime get end => DateTime(start.year, start.month, start.day + 7);

  bool contains(DateTime moment) =>
      !moment.isBefore(start) && moment.isBefore(end);

  /// 「2026年 第2周」。
  String get label => '$year年 第$week周';

  @override
  bool operator ==(Object other) =>
      other is WeekSpan &&
      other.year == year &&
      other.week == week &&
      other.start == start;

  @override
  int get hashCode => Object.hash(year, week, start);
}

DateTime _mondayOf(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - 1));

/// 两个日历日之间隔了几天。
///
/// 不用 `difference().inDays`：本地时间跨夏令时后一天可能只有 23 小时，
/// 截断成整天会少算一天，周数、周选择器的边界都会跟着错。
int _daysBetween(DateTime from, DateTime to) {
  int dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return dayNumber(to) - dayNumber(from);
}

/// [year] 年第 1 周的周一。第 1 周含当年第一个周四，也就是含 1 月 4 日。
DateTime _firstMonday(int year) => _mondayOf(DateTime(year, 1, 4));

/// 某年的第 [week] 周。
WeekSpan weekOfYear(int year, int week) {
  final first = _firstMonday(year);
  return WeekSpan(
    year: year,
    week: week,
    start: DateTime(first.year, first.month, first.day + (week - 1) * 7),
  );
}

/// 某年共多少周（52 或 53）。
///
/// ISO 8601：1 月 1 日是周四，或者闰年且 1 月 1 日是周三时，这一年有 53 周。
int weeksInYear(int year) {
  final jan1 = DateTime(year, 1, 1);
  // 二月最后一天是 29 日就是闰年。
  final leap = DateTime(year, 3, 0).day == 29;
  return jan1.weekday == DateTime.thursday ||
          (leap && jan1.weekday == DateTime.wednesday)
      ? 53
      : 52;
}

/// 某天所在的周。周四所在的年份就是这个周的年份。
WeekSpan weekOf(DateTime day) {
  final monday = _mondayOf(day);
  final year = DateTime(monday.year, monday.month, monday.day + 3).year;
  final first = _firstMonday(year);
  return WeekSpan(
    year: year,
    week: _daysBetween(first, monday) ~/ 7 + 1,
    start: monday,
  );
}

/// [week] 的前（负数）或后（正数）第几周，跨年时自动落到相邻年份。
WeekSpan weekShifted(WeekSpan week, int offset) => weekOf(
  DateTime(week.start.year, week.start.month, week.start.day + offset * 7),
);

/// [year] 年里可以选的周，按时间正序排列；没有可选的周时是空列表。
///
/// 什么时候是空的、从哪一周开始，见 [selectableWeeksIn]。
List<WeekSpan> selectableWeeks(
  int year, {
  required WeekSpan earliest,
  required DateTime today,
}) {
  final count = selectableWeeksIn(year, earliest: earliest, today: today);
  if (count == 0) return const [];
  final first = weekOfYear(year, 1);
  final from = first.start.isBefore(earliest.start) ? earliest.week : 1;
  return [
    for (var week = from; week < from + count; week++) weekOfYear(year, week),
  ];
}

/// [week] 的前（-1）或后（+1）一周；到头时是 null。
///
/// 头有两处：第一笔账所在的 [earliest]（往前到头），以及 [today] 所在的周
/// （往后到头）。跨年时会落到相邻年份的第一周或最后一周。
WeekSpan? neighbourWeek(
  WeekSpan week,
  int delta, {
  required WeekSpan earliest,
  required DateTime today,
}) {
  if (delta == 0) return week;
  final target = weekShifted(week, delta);
  final latest = currentWeek(today);
  final floor = earliest.start.isBefore(latest.start) ? earliest : latest;
  if (target.start.isBefore(floor.start)) return null;
  if (target.start.isAfter(latest.start)) return null;
  return target;
}

/// 今天所在的周。
WeekSpan currentWeek(DateTime today) => weekOf(today);

/// [year] 年有多少周可以选：从 [earliest]（第一笔账所在的那一周）到
/// [today] 所在的周，没有写死的年份下限。
///
/// 整年在第一笔账之前、或者还没开始的年份是 0；今年只到本周为止。
int selectableWeeksIn(
  int year, {
  required WeekSpan earliest,
  required DateTime today,
}) {
  final current = currentWeek(today);
  final first = weekOfYear(year, 1);
  final last = weekOfYear(year, weeksInYear(year));
  // 用周（而不是年份）比较：一周可能跨年，周一和周四不在同一年。
  if (first.start.isAfter(current.start)) return 0;
  if (last.start.isBefore(earliest.start)) return 0;
  // 下限落在这一年中间时，从下限那一周开始数。
  final from = first.start.isBefore(earliest.start) ? earliest.week : 1;
  final to = last.start.isAfter(current.start) ? current.week : last.week;
  return to - from + 1;
}

/// 把 [week] 夹到可选范围内：从 [earliest]（第一笔账所在的那一周）到
/// [today] 所在的周。
WeekSpan clampSelectableWeek(
  WeekSpan week, {
  required WeekSpan earliest,
  required DateTime today,
}) {
  final latest = currentWeek(today);
  // 下限比本周还晚时（第一笔账在将来，正常不会发生），以本周为准。
  final floor = earliest.start.isBefore(latest.start) ? earliest : latest;
  if (week.start.isBefore(floor.start)) return floor;
  if (week.start.isAfter(latest.start)) return latest;
  return week;
}
