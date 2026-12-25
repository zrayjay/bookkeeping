import 'dart:io';

import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/chat/chat_history_limits.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/infrastructure/settings/device_chat_history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('chat-history-');
    SharedPreferences.setMockInitialValues({
      DeviceChatHistoryStore.legacyDiskKey: '[{"role":"user","content":"旧记录"}]',
    });
  });

  tearDown(() async {
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  test(
    'device chat history survives restart and drops leftover disk cache',
    () async {
      final store = DeviceChatHistoryStore(
        directory: directory,
        clock: FixedClock(DateTime(2026, 12, 24, 15)),
      );
      await store.save(const [
        ChatMessage(role: ChatRole.user, content: '这个月花了多少'),
      ]);

      expect((await store.load()).single.content, '这个月花了多少');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(DeviceChatHistoryStore.legacyDiskKey), isNull);

      final restarted = DeviceChatHistoryStore(
        directory: directory,
        clock: FixedClock(DateTime(2026, 12, 24, 16)),
      );
      expect((await restarted.load()).single.content, '这个月花了多少');
    },
  );

  test(
    'device chat history expires after one day and can be cleared',
    () async {
      final store = DeviceChatHistoryStore(
        directory: directory,
        clock: FixedClock(DateTime(2026, 12, 24, 15)),
      );
      await store.save([
        ChatMessage(
          role: ChatRole.assistant,
          content: '请确认删除。',
          turn: const ChatTurn(
            reply: '请确认删除。',
            pending: ChatPendingAction(
              kind: ChatPendingKind.deleteEntry,
              title: '确认删除这笔账单？',
              detail: '面馆 ¥18.50',
              payload: {'id': 'tx-1'},
            ),
          ),
        ),
      ]);

      final sameSession = await store.load();
      expect(sameSession.single.turn?.pending?.payload['id'], 'tx-1');

      final restored = DeviceChatHistoryStore(
        directory: directory,
        clock: FixedClock(DateTime(2026, 12, 24, 16)),
      );
      expect((await restored.load()).single.turn?.pending, isNull);

      final expired = DeviceChatHistoryStore(
        directory: directory,
        clock: FixedClock(DateTime(2026, 12, 25, 16)),
      );
      expect(await expired.load(), isEmpty);

      await store.save(const [
        ChatMessage(role: ChatRole.user, content: '还在吗'),
      ]);
      await store.clear();
      expect(await store.load(), isEmpty);
      expect(
        File(
          '${directory.path}/${DeviceChatHistoryStore.fileName}',
        ).existsSync(),
        isFalse,
      );
    },
  );

  test('device chat history stays within message and byte limits', () async {
    final store = DeviceChatHistoryStore(directory: directory);
    await store.save([
      for (var i = 0; i < 80; i++)
        ChatMessage(role: ChatRole.user, content: '很长的问题$i ${'字' * 1800}'),
    ]);

    final loaded = await store.load();
    expect(loaded.length, lessThanOrEqualTo(ChatHistoryLimits.maxMessages));
    expect(loaded.last.content, contains('很长的问题79'));
    final file = File('${directory.path}/${DeviceChatHistoryStore.fileName}');
    expect(
      file.lengthSync(),
      lessThanOrEqualTo(ChatHistoryLimits.maxBytes + 200),
    );
  });
}
