DateTime asLocalTime(DateTime value) => value.isUtc ? value.toLocal() : value;

DateTime? parseLocalTime(String raw) {
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) return null;
  return asLocalTime(parsed);
}

String storeLocalTime(DateTime value) => asLocalTime(value).toIso8601String();

bool isAfterToday(DateTime value, DateTime now) {
  final local = asLocalTime(value);
  final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
  return local.isAfter(end);
}
