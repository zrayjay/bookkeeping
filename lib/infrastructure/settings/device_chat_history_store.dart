import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/time/clock.dart';
import '../../domain/chat/chat_history_codec.dart';
import '../../domain/chat/chat_history_limits.dart';
import '../../domain/chat/entities/chat_message.dart';
import '../../domain/chat/ports/chat_history_store.dart';

class DeviceChatHistoryStore implements ChatHistoryStore {
  DeviceChatHistoryStore({
    Directory? directory,
    Clock clock = const SystemClock(),
  }) : _directory = directory,
       _clock = clock;

  static const fileName = 'chat_history_v2.json';
  static const legacyDiskKey = 'chat_history_v1';

  final Directory? _directory;
  final Clock _clock;
  List<ChatMessage>? _cache;
  Future<void>? _ready;
  Future<void> _queue = Future.value();

  Future<void> _ensureReady() {
    return _ready ??= () async {
      await _purgeLegacyDiskCache();
    }();
  }

  Future<void> _purgeLegacyDiskCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(legacyDiskKey);
    } catch (_) {}
  }

  Future<File> _file() async {
    final root = _directory ?? await getApplicationDocumentsDirectory();
    if (!root.existsSync()) {
      root.createSync(recursive: true);
    }
    return File(p.join(root.path, fileName));
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  @override
  Future<List<ChatMessage>> load() {
    return _enqueue(() async {
      await _ensureReady();
      if (_cache != null) return List.of(_cache!);
      final restored = await _readFromDisk();
      _cache = restored;
      return List.of(restored);
    });
  }

  @override
  Future<void> save(List<ChatMessage> messages) {
    return _enqueue(() async {
      await _ensureReady();
      final bounded = ChatHistoryCodec.bound(messages);
      _cache = bounded;
      await _writeToDisk(bounded);
    });
  }

  @override
  Future<void> clear() {
    return _enqueue(() async {
      await _ensureReady();
      _cache = const [];
      final file = await _file();
      if (file.existsSync()) {
        await file.delete();
      }
    });
  }

  Future<List<ChatMessage>> _readFromDisk() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return const [];
      if (file.lengthSync() > ChatHistoryLimits.maxBytes * 2) {
        await file.delete();
        return const [];
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) {
        await file.delete();
        return const [];
      }
      final savedAt = DateTime.tryParse(raw['savedAt']?.toString() ?? '');
      if (savedAt == null ||
          _clock.now().difference(savedAt) > ChatHistoryLimits.ttl) {
        await file.delete();
        return const [];
      }
      return ChatHistoryCodec.decode(raw['messages'], expirePending: true);
    } catch (_) {
      try {
        final file = await _file();
        if (file.existsSync()) await file.delete();
      } catch (_) {}
      return const [];
    }
  }

  Future<void> _writeToDisk(List<ChatMessage> messages) async {
    final file = await _file();
    if (messages.isEmpty) {
      if (file.existsSync()) await file.delete();
      return;
    }
    final payload = jsonEncode({
      'savedAt': _clock.now().toIso8601String(),
      'messages': ChatHistoryCodec.encode(messages),
    });
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(payload, flush: true);
    if (file.existsSync()) {
      await file.delete();
    }
    await temp.rename(file.path);
  }
}
