import 'dart:convert';
import 'dart:io';

import 'package:bookkeeping/core/logging/app_log.dart';
import 'package:bookkeeping/core/logging/log_entry.dart';
import 'package:bookkeeping/core/logging/log_level.dart';
import 'package:bookkeeping/core/logging/log_limits.dart';
import 'package:bookkeeping/core/logging/log_redactor.dart';
import 'package:bookkeeping/infrastructure/logging/file_app_log_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_app_log_store.dart';
import 'package:flutter_test/flutter_test.dart';

LogEntry _entry(int index, {String message = 'ok', String? detail}) {
  return LogEntry(
    time: DateTime(2026, 12, 23, 10, 0, index % 60),
    level: LogLevel.info,
    tag: 'test',
    message: '$message-$index',
    detail: detail,
  );
}

void main() {
  test('redacts secrets and clips oversized fields', () async {
    final store = InMemoryAppLogStore();
    AppLog.store = store;
    await AppLog.info(
      'model',
      'Authorization: Bearer secret-token api_key=abcd1234 sk-abcdefghijk',
      detail: 'x' * 4000,
    );
    final items = await store.read();
    expect(items, hasLength(1));
    expect(items.first.message, contains('***'));
    expect(items.first.message, contains('api_key=***'));
    expect(items.first.message, contains('sk-***'));
    expect(items.first.message, isNot(contains('secret-token')));
    expect(items.first.message, isNot(contains('abcd1234')));
    expect(items.first.detail!.length, lessThanOrEqualTo(LogLimits.maxDetailChars + 1));
    expect(redactLogText('token=hello'), 'token=***');
  });

  test('in-memory store drops oldest entries when line or byte caps are hit', () async {
    final store = InMemoryAppLogStore(maxLines: 5, maxBytes: 400);
    for (var i = 0; i < 12; i++) {
      await store.append(_entry(i, message: 'memory-cap-entry'));
    }
    expect(store.length, lessThanOrEqualTo(5));
    expect(store.bytes, lessThanOrEqualTo(400));
    final items = await store.read();
    expect(items.first.message, 'memory-cap-entry-11');
    expect(items.any((item) => item.message.endsWith('-0')), isFalse);
  });

  test('file store keeps newest lines and stays under byte and line caps', () async {
    final dir = await Directory.systemTemp.createTemp('bookkeeping-logs-');
    addTearDown(() => dir.delete(recursive: true));
    final store = FileAppLogStore(directory: dir, maxBytes: 600, maxLines: 4, maxLineBytes: 300);
    for (var i = 0; i < 10; i++) {
      await store.append(_entry(i, message: 'file-line'));
    }
    final file = File('${dir.path}${Platform.pathSeparator}logs${Platform.pathSeparator}app.log');
    expect(await file.length(), lessThanOrEqualTo(600));
    final lines = (await file.readAsLines()).where((line) => line.trim().isNotEmpty).toList();
    expect(lines.length, lessThanOrEqualTo(4));
    final items = await store.read();
    expect(items.first.message, 'file-line-9');
    expect(items.any((item) => item.message == 'file-line-0'), isFalse);
  });

  test('file store trims by bytes even when line count is under the line cap', () async {
    final dir = await Directory.systemTemp.createTemp('bookkeeping-logs-bytes-');
    addTearDown(() => dir.delete(recursive: true));
    final store = FileAppLogStore(directory: dir, maxBytes: 280, maxLines: 50, maxLineBytes: 200);
    for (var i = 0; i < 8; i++) {
      await store.append(_entry(i, message: 'byte-cap', detail: 'detail-payload-$i'));
    }
    final file = File('${dir.path}${Platform.pathSeparator}logs${Platform.pathSeparator}app.log');
    expect(await file.length(), lessThanOrEqualTo(280));
    final items = await store.read();
    expect(items, isNotEmpty);
    expect(items.first.message, 'byte-cap-7');
    expect(utf8.encode(await file.readAsString()).length, lessThanOrEqualTo(280));
  });
}
