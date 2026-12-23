import 'dart:convert';

import 'log_entry.dart';
import 'log_level.dart';
import 'log_limits.dart';

class BoundedLogBuffer {
  BoundedLogBuffer({
    this.maxLines = LogLimits.maxLines,
    this.maxBytes = LogLimits.maxMemoryBytes,
  });

  final int maxLines;
  final int maxBytes;
  final List<LogEntry> _entries = [];
  int _bytes = 0;

  int get length => _entries.length;
  int get bytes => _bytes;

  void add(LogEntry entry) {
    final clipped = clipLogEntry(entry);
    _entries.add(clipped);
    _bytes += entryBytes(clipped);
    _trim();
  }

  List<LogEntry> read({LogLevel? level}) {
    final items = level == null ? _entries : _entries.where((item) => item.level == level);
    return items.toList().reversed.toList();
  }

  void clear() {
    _entries.clear();
    _bytes = 0;
  }

  String exportText() {
    return _entries.map((item) => item.toLine()).join('\n');
  }

  void _trim() {
    while (_entries.isNotEmpty && (_entries.length > maxLines || _bytes > maxBytes)) {
      final removed = _entries.removeAt(0);
      _bytes -= entryBytes(removed);
      if (_bytes < 0) _bytes = 0;
    }
  }
}

int entryBytes(LogEntry entry) => utf8.encode(jsonEncode(entry.toJson())).length + 1;
