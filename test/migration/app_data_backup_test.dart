import 'dart:convert';

import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final clock = FixedClock(DateTime(2026, 12, 25, 18));

  Future<
      ({
        InMemoryLedgerRepository repo,
        InMemoryAssistantProfileStore assistant,
        InMemoryChatFaqStore faqs,
        InMemoryChatSkillStore skills,
        InMemoryChatHistoryStore history,
        InMemoryModelCatalogCache catalog,
        InMemoryModelSettingsStore settings,
      })> seededSource() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final assistant = InMemoryAssistantProfileStore(const AssistantProfile(name: '阿账'));
    final faqs = InMemoryChatFaqStore(const [
      ChatFaq(id: 'faq_custom', text: '今天午饭花了多少', sortOrder: 1),
    ]);
    final skills = InMemoryChatSkillStore({'analysis'});
    final history = InMemoryChatHistoryStore();
    await history.save(const [
      ChatMessage(role: ChatRole.user, content: '这个月花了多少'),
      ChatMessage(role: ChatRole.assistant, content: '这个月支出 18.50 元'),
    ]);
    final catalog = InMemoryModelCatalogCache();
    await catalog.save(
      vendorId: 'zhipu',
      baseUrl: 'https://example.com/v1',
      models: const ['glm-4.5', 'glm-4.6'],
    );
    final settings = InMemoryModelSettingsStore(
      const ModelSettings(
        enabled: true,
        baseUrl: 'https://example.com/v1',
        apiKey: 'sk-secret',
        model: 'glm-4.5',
        vendorId: 'zhipu',
      ),
    );
    return (
      repo: repo,
      assistant: assistant,
      faqs: faqs,
      skills: skills,
      history: history,
      catalog: catalog,
      settings: settings,
    );
  }

  test('full app backup roundtrip keeps assistant chat faqs skills and model list', () async {
    final source = await seededSource();
    final exported = await ExportLedgerBackup(
      repository: source.repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: source.settings,
      clock: clock,
      assistantStore: source.assistant,
      faqStore: source.faqs,
      skillStore: source.skills,
      historyStore: source.history,
      catalogCache: source.catalog,
    ).call();
    expect(exported.isSuccess, isTrue);
    expect(utf8.decode(exported.requireValue), isNot(contains('sk-secret')));

    final decoded = const LedgerBackupCodec().decode(exported.requireValue);
    expect(decoded.isSuccess, isTrue);
    expect(decoded.requireValue.includesAppData, isTrue);
    expect(decoded.requireValue.assistantName, '阿账');
    expect(decoded.requireValue.chatFaqs.single.text, '今天午饭花了多少');
    expect(decoded.requireValue.disabledSkillIds, {'analysis'});
    expect(decoded.requireValue.chatHistory, hasLength(2));
    expect(
      decoded.requireValue.modelCatalog['zhipu|https://example.com/v1'],
      ['glm-4.5', 'glm-4.6'],
    );

    final targetRepo = InMemoryLedgerRepository();
    await targetRepo.ensureSeeded();
    final targetAssistant = InMemoryAssistantProfileStore();
    final targetFaqs = InMemoryChatFaqStore();
    final targetSkills = InMemoryChatSkillStore();
    final targetHistory = InMemoryChatHistoryStore();
    final targetCatalog = InMemoryModelCatalogCache();
    final targetSettings = InMemoryModelSettingsStore(
      const ModelSettings(
        enabled: false,
        baseUrl: '',
        apiKey: 'keep-me',
        model: '',
      ),
    );

    final restored = await RestoreLedgerBackup(
      repository: targetRepo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: targetSettings,
      assistantStore: targetAssistant,
      faqStore: targetFaqs,
      skillStore: targetSkills,
      historyStore: targetHistory,
      catalogCache: targetCatalog,
    ).call(decoded.requireValue);

    expect(restored.isSuccess, isTrue);
    expect((await targetAssistant.load()).name, '阿账');
    expect((await targetFaqs.load()).single.text, '今天午饭花了多少');
    expect(await targetSkills.loadDisabledIds(), {'analysis'});
    expect((await targetHistory.load()).map((item) => item.content), [
      '这个月花了多少',
      '这个月支出 18.50 元',
    ]);
    expect(
      await targetCatalog.load(vendorId: 'zhipu', baseUrl: 'https://example.com/v1'),
      ['glm-4.5', 'glm-4.6'],
    );
    expect((await targetSettings.load()).model, 'glm-4.5');
    expect((await targetSettings.load()).apiKey, 'keep-me');
  });

  test('legacy backup without app data leaves chat settings untouched', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      clock: clock,
    ).call();
    final decoded = const LedgerBackupCodec().decode(exported.requireValue).requireValue;
    expect(decoded.includesAppData, isFalse);

    final assistant = InMemoryAssistantProfileStore(const AssistantProfile(name: '本地助手'));
    final faqs = InMemoryChatFaqStore(const [
      ChatFaq(id: 'faq_local', text: '本地问题', sortOrder: 1),
    ]);
    final restored = await RestoreLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(),
      assistantStore: assistant,
      faqStore: faqs,
      skillStore: InMemoryChatSkillStore(),
      historyStore: InMemoryChatHistoryStore(),
      catalogCache: InMemoryModelCatalogCache(),
    ).call(decoded);

    expect(restored.isSuccess, isTrue);
    expect((await assistant.load()).name, '本地助手');
    expect((await faqs.load()).single.text, '本地问题');
  });

  test('preview still accepts a picked full backup file', () async {
    final source = await seededSource();
    final exported = await ExportLedgerBackup(
      repository: source.repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: source.settings,
      clock: clock,
      assistantStore: source.assistant,
      faqStore: source.faqs,
      skillStore: source.skills,
      historyStore: source.history,
      catalogCache: source.catalog,
    ).call();
    final preview = PreviewLedgerBackup().call(
      PickedBackupFile(name: '记账备份.json', bytes: exported.requireValue),
    );
    expect(preview.isSuccess, isTrue);
    expect(preview.requireValue.backup.assistantName, '阿账');
  });
}
