import 'dart:io';

import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/policies/model_endpoint_policy.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/platform/app_platform.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/settings/device_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/settings/device_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/settings/device_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/settings/device_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/settings/device_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/settings/platform_aware_model_settings_store.dart';
import 'package:bookkeeping/domain/chat/ports/chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final clock = FixedClock(DateTime(2026, 12, 25, 19));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('device stores roundtrip assistant faqs skills history and model cache', () async {
    final dir = await Directory.systemTemp.createTemp('device-app-data-migrate');
    addTearDown(() => dir.delete(recursive: true));

    final sourceRepo = InMemoryLedgerRepository();
    await sourceRepo.ensureSeeded();
    final sourceAssistant = DeviceAssistantProfileStore();
    final sourceFaqs = DeviceChatFaqStore();
    final sourceSkills = DeviceChatSkillStore();
    final sourceHistory = DeviceChatHistoryStore(
      directory: dir,
      clock: FixedClock(DateTime(2026, 12, 24, 19)),
    );
    final sourceCatalog = DeviceModelCatalogCache();
    await sourceAssistant.save(const AssistantProfile(name: '阿账'));
    await sourceFaqs.save(const [
      ChatFaq(id: 'faq_custom', text: '今天午饭花了多少', sortOrder: 1),
    ]);
    await sourceSkills.saveDisabledIds({'analysis', 'inbox'});
    await sourceHistory.save(const [
      ChatMessage(role: ChatRole.user, content: '这个月花了多少'),
    ]);
    await sourceCatalog.save(
      vendorId: 'zhipu',
      baseUrl: 'https://example.com/v1/',
      models: const ['glm-4.5'],
    );

    final exported = await ExportLedgerBackup(
      repository: sourceRepo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'http://10.0.2.2:11434/v1',
          apiKey: 'sk-secret',
          model: 'qwen',
          vendorId: 'ollama',
        ),
      ),
      clock: clock,
      assistantStore: sourceAssistant,
      faqStore: sourceFaqs,
      skillStore: sourceSkills,
      historyStore: sourceHistory,
      catalogCache: sourceCatalog,
    ).call();
    expect(exported.isSuccess, isTrue);
    final backup = const LedgerBackupCodec().decode(exported.requireValue).requireValue;
    expect(backup.modelSettings.baseUrl, 'http://10.0.2.2:11434/v1');
    expect(backup.modelSettings.apiKey, isEmpty);

    SharedPreferences.setMockInitialValues({});
    final targetDir = await Directory.systemTemp.createTemp('device-app-data-target');
    addTearDown(() => targetDir.delete(recursive: true));
    final targetRepo = InMemoryLedgerRepository();
    await targetRepo.ensureSeeded();
    final targetAssistant = DeviceAssistantProfileStore();
    final targetFaqs = DeviceChatFaqStore();
    final targetSkills = DeviceChatSkillStore();
    final targetHistory = DeviceChatHistoryStore(directory: targetDir, clock: clock);
    final targetCatalog = DeviceModelCatalogCache();
    final targetSettings = InMemoryModelSettingsStore(
      const ModelSettings(
        enabled: false,
        baseUrl: '',
        apiKey: 'keep-me',
        model: '',
      ),
    );
    await targetAssistant.save(const AssistantProfile(name: '本地助手'));
    await targetHistory.save(const [
      ChatMessage(role: ChatRole.user, content: '旧对话'),
    ]);

    final restored = await RestoreLedgerBackup(
      repository: targetRepo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: targetSettings,
      assistantStore: targetAssistant,
      faqStore: targetFaqs,
      skillStore: targetSkills,
      historyStore: targetHistory,
      catalogCache: targetCatalog,
    ).call(backup);

    expect(restored.isSuccess, isTrue);
    expect((await targetAssistant.load()).name, '阿账');
    expect((await targetFaqs.load()).single.text, '今天午饭花了多少');
    expect(await targetSkills.loadDisabledIds(), {'analysis', 'inbox'});
    expect((await targetHistory.load()).single.content, '这个月花了多少');
    expect(
      await targetCatalog.load(vendorId: 'zhipu', baseUrl: 'https://example.com/v1'),
      ['glm-4.5'],
    );
    expect((await targetSettings.load()).apiKey, 'keep-me');
    expect((await targetSettings.load()).baseUrl, 'http://10.0.2.2:11434/v1');

    final restartedAfterRestore = DeviceChatHistoryStore(
      directory: targetDir,
      clock: FixedClock(DateTime(2026, 12, 26, 18)),
    );
    expect((await restartedAfterRestore.load()).single.content, '这个月花了多少');
  });

  test('ios export and failed restore keep the persisted emulator model address', () async {
    final inner = InMemoryModelSettingsStore();
    await inner.save(
      const ModelSettings(
        enabled: true,
        baseUrl: 'http://10.0.2.2:11434/v1',
        apiKey: 'keep-me',
        model: 'qwen',
        vendorId: 'ollama',
      ),
    );
    final aware = PlatformAwareModelSettingsStore(
      inner,
      const ModelEndpointPolicy(AppPlatform.ios),
    );
    expect((await aware.load()).baseUrl, isEmpty);

    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final exported = await ExportLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: aware.persisted,
      clock: clock,
    ).call();
    expect(
      const LedgerBackupCodec().decode(exported.requireValue).requireValue.modelSettings.baseUrl,
      'http://10.0.2.2:11434/v1',
    );

    final source = InMemoryLedgerRepository();
    await source.ensureSeeded();
    final incomingFull = await ExportLedgerBackup(
      repository: source,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://example.com/v1',
          apiKey: '',
          model: 'glm-4.5',
          vendorId: 'zhipu',
        ),
      ),
      clock: clock,
      assistantStore: InMemoryAssistantProfileStore(const AssistantProfile(name: '阿账')),
      faqStore: InMemoryChatFaqStore(),
      skillStore: InMemoryChatSkillStore(),
      historyStore: InMemoryChatHistoryStore(),
      catalogCache: InMemoryModelCatalogCache(),
    ).call();
    final fullBackup = const LedgerBackupCodec().decode(incomingFull.requireValue).requireValue;

    final restored = await RestoreLedgerBackup(
      repository: repo,
      budgetStore: InMemoryBudgetStore(),
      settingsStore: aware.persisted,
      assistantStore: InMemoryAssistantProfileStore(),
      faqStore: _FailOnceFaqStore(),
      skillStore: InMemoryChatSkillStore(),
      historyStore: InMemoryChatHistoryStore(),
      catalogCache: InMemoryModelCatalogCache(),
    ).call(fullBackup);
    expect(restored.isFailure, isTrue);
    expect((await inner.load()).baseUrl, 'http://10.0.2.2:11434/v1');
    expect((await inner.load()).apiKey, 'keep-me');
    expect((await inner.load()).model, 'qwen');
  });
}

class _FailOnceFaqStore implements ChatFaqStore {
  var _saves = 0;

  @override
  Future<List<ChatFaq>> load() async => const [];

  @override
  Future<void> save(List<ChatFaq> faqs) async {
    _saves += 1;
    if (_saves == 1) {
      throw StateError('faq save failed');
    }
  }
}
