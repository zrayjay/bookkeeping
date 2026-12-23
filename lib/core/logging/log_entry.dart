import 'log_level.dart';

class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.detail,
  });

  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;
  final String? detail;

  Map<String, Object?> toJson() {
    return {
      't': time.toIso8601String(),
      'l': level.code,
      'tag': tag,
      'msg': message,
      if (detail != null && detail!.isNotEmpty) 'd': detail,
    };
  }

  factory LogEntry.fromJson(Map<String, Object?> json) {
    return LogEntry(
      time: DateTime.tryParse('${json['t'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      level: LogLevelLabel.parse('${json['l'] ?? 'INFO'}'),
      tag: '${json['tag'] ?? 'app'}',
      message: '${json['msg'] ?? ''}',
      detail: json['d'] == null ? null : '${json['d']}',
    );
  }

  String toLine() {
    final buffer = StringBuffer()
      ..write(time.toIso8601String())
      ..write(' ')
      ..write(level.code)
      ..write(' [')
      ..write(tag)
      ..write('] ')
      ..write(message);
    if (detail != null && detail!.isNotEmpty) {
      buffer
        ..write('\n')
        ..write(detail);
    }
    return buffer.toString();
  }
}
