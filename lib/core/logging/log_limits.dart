import 'dart:convert';

import 'log_entry.dart';

class LogLimits {
  static const maxFileBytes = 256 * 1024;
  static const maxMemoryBytes = 256 * 1024;
  static const maxLines = 800;
  static const maxLineBytes = 8 * 1024;
  static const maxMessageChars = 400;
  static const maxDetailChars = 3000;
  static const maxTagChars = 40;
}

String clipLogText(String input, int maxChars) {
  var clipped = input;
  if (clipped.length > maxChars) {
    clipped = clipped.substring(0, maxChars);
  }
  final bytes = utf8.encode(clipped);
  if (bytes.length <= maxChars * 3 && clipped.length <= maxChars) {
    return clipped == input ? input : '$clipped…';
  }
  var end = clipped.length;
  while (end > 0 && utf8.encode(clipped.substring(0, end)).length > maxChars * 3) {
    end -= 1;
  }
  return '${clipped.substring(0, end)}…';
}

LogEntry clipLogEntry(LogEntry entry) {
  return LogEntry(
    time: entry.time,
    level: entry.level,
    tag: clipLogText(entry.tag, LogLimits.maxTagChars),
    message: clipLogText(entry.message, LogLimits.maxMessageChars),
    detail: entry.detail == null || entry.detail!.isEmpty
        ? null
        : clipLogText(entry.detail!, LogLimits.maxDetailChars),
  );
}
