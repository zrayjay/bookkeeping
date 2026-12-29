import '../../../core/time/local_time.dart';
import '../entities/recurring_rule.dart';

class RecurringSchedulePolicy {
  const RecurringSchedulePolicy();

  static const maxCatchUp = 36;

  DateTime dateOnly(DateTime value) {
    final local = asLocalTime(value);
    return DateTime(local.year, local.month, local.day);
  }

  DateTime occurredAt(DateTime dueAt) {
    final day = dateOnly(dueAt);
    return DateTime(day.year, day.month, day.day, 9);
  }

  RecurringRule seeded({
    required RecurringRule rule,
    required DateTime startAt,
  }) {
    final start = dateOnly(startAt);
    return rule.copyWith(
      anchorDay: start.day,
      anchorMonth: rule.frequency == RecurringFrequency.yearly ? start.month : null,
      weekday: rule.frequency == RecurringFrequency.weekly ? start.weekday : null,
      nextDueAt: start,
    );
  }

  DateTime advance(RecurringRule rule, DateTime from) {
    final interval = rule.interval < 1 ? 1 : rule.interval;
    final day = dateOnly(from);
    switch (rule.frequency) {
      case RecurringFrequency.daily:
        return day.add(Duration(days: interval));
      case RecurringFrequency.weekly:
        return day.add(Duration(days: 7 * interval));
      case RecurringFrequency.monthly:
        return _addMonths(day, interval, rule.anchorDay);
      case RecurringFrequency.yearly:
        return _addMonths(day, 12 * interval, rule.anchorDay, month: rule.anchorMonth);
    }
  }

  List<DateTime> dueOccurrences(RecurringRule rule, DateTime now) {
    if (!rule.enabled) return const [];
    final today = dateOnly(now);
    final end = rule.endAt == null ? null : dateOnly(rule.endAt!);
    final items = <DateTime>[];
    var cursor = dateOnly(rule.nextDueAt);
    while (!cursor.isAfter(today) && items.length < maxCatchUp) {
      if (end != null && cursor.isAfter(end)) break;
      items.add(cursor);
      cursor = advance(rule, cursor);
    }
    return items;
  }

  bool ended(RecurringRule rule, DateTime nextDue) {
    final end = rule.endAt;
    if (end == null) return false;
    return dateOnly(nextDue).isAfter(dateOnly(end));
  }

  DateTime _addMonths(DateTime from, int months, int anchorDay, {int? month}) {
    final targetMonth = month ?? from.month;
    final total = (from.year * 12 + targetMonth - 1) + months;
    final year = total ~/ 12;
    final nextMonth = total % 12 + 1;
    final lastDay = DateTime(year, nextMonth + 1, 0).day;
    final day = anchorDay > lastDay ? lastDay : anchorDay;
    return DateTime(year, nextMonth, day);
  }
}
