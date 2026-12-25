import 'package:bookkeeping/application/chat/assistant_profile_commands.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saves a custom assistant name and can reset it', () async {
    final store = InMemoryAssistantProfileStore();
    expect((await store.load()).name, AssistantProfile.defaultName);

    final saved = await SaveAssistantName(store).call(' 账账 ');
    expect(saved.requireValue.name, '账账');
    expect((await store.load()).name, '账账');

    final reset = await ResetAssistantName(store).call();
    expect(reset.name, AssistantProfile.defaultName);
    expect((await store.load()).name, AssistantProfile.defaultName);
  });

  test('rejects empty or too long assistant names', () async {
    final store = InMemoryAssistantProfileStore();
    final save = SaveAssistantName(store);
    expect((await save.call('   ')).failure.message, '请填写助手名字');
    expect((await save.call('一二三四五六七八九十一二三')).failure.message, '助手名字最多 12 个字');
    expect((await store.load()).name, AssistantProfile.defaultName);
  });
}
