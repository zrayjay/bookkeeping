import 'dart:convert';

import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/application/migration/migration_commands.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/chat/entities/assistant_profile.dart';
import 'package:bookkeeping/domain/chat/entities/chat_faq.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/domain/chat/ports/chat_faq_store.dart';
import 'package:bookkeeping/domain/migration/ledger_backup.dart';
import 'package:bookkeeping/features/settings/migration_page.dart';
import 'package:bookkeeping/infrastructure/migration/ledger_backup_codec.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_assistant_profile_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_category_budget_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_recurring_rule_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_faq_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_history_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_chat_skill_store.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_catalog_cache.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const codec = LedgerBackupCodec();
  final clock = FixedClock(DateTime(2026, 12, 25, 18, 30));

  Map<String, Object?> decodeMap(List<int> bytes) {
    return Map<String, Object?>.from(jsonDecode(utf8.decode(bytes)) as Map);
  }

  List<int> resign(Map<String, Object?> json) {
    final payload = Map<String, Object?>.from(json)..remove('checksum');
    final checksum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    return utf8.encode(jsonEncode({...payload, 'checksum': checksum}));
  }

  Future<_AppFixture> sourceFixture() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final assistant = InMemoryAssistantProfileStore(const AssistantProfile(name: '阿账'));
    final faqs = InMemoryChatFaqStore(const [
      ChatFaq(id: 'faq_custom', text: '今天午饭花了多少', sortOrder: 1),
      ChatFaq(id: 'faq_assets', text: '现在总资产多少', sortOrder: 2),
    ]);
    final skills = InMemoryChatSkillStore({'analysis', 'annual_bills'});
    final history = InMemoryChatHistoryStore();
    await history.save(const [
      ChatMessage(role: ChatRole.user, content: '这个月花了多少'),
      ChatMessage(
        role: ChatRole.assistant,
        content: '这个月支出 18.50 元',
        turn: ChatTurn(reply: '这个月支出 18.50 元', usedTools: ['query_ledger']),
      ),
    ]);
    final catalog = InMemoryModelCatalogCache();
    await catalog.save(
      vendorId: 'zhipu',
      baseUrl: 'https://example.com/v1/',
      models: const ['glm-4.5', 'glm-4.6'],
    );
    return _AppFixture(
      repo: repo,
      assistant: assistant,
      faqs: faqs,
      skills: skills,
      history: history,
      catalog: catalog,
      settings: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://example.com/v1',
          apiKey: 'sk-secret',
          model: 'glm-4.5',
          vendorId: 'zhipu',
        ),
      ),
      budget: InMemoryBudgetStore(),
    );
  }

  Future<List<int>> exportFixture(_AppFixture fixture) async {
    final exported = await ExportLedgerBackup(
      repository: fixture.repo,
      budgetStore: fixture.budget,
      settingsStore: fixture.settings,
      clock: clock,
      assistantStore: fixture.assistant,
      faqStore: fixture.faqs,
      skillStore: fixture.skills,
      historyStore: fixture.history,
      catalogCache: fixture.catalog,
    ).call();
    expect(exported.isSuccess, isTrue, reason: exported.isFailure ? exported.failure.message : '');
    return exported.requireValue;
  }

  test('full backup keeps chat turns, skill switches and trailing-slash model cache', () async {
    final source = await sourceFixture();
    await source.budget.saveMonthlyFen(180000);
    final decoded = codec.decode(await exportFixture(source));
    expect(decoded.isSuccess, isTrue, reason: decoded.isFailure ? decoded.failure.message : '');
    final backup = decoded.requireValue;
    expect(backup.includesAppData, isTrue);
    expect(backup.assistantName, '阿账');
    expect(backup.chatFaqs.map((item) => item.text), ['今天午饭花了多少', '现在总资产多少']);
    expect(backup.disabledSkillIds, {'analysis', 'annual_bills'});
    expect(backup.chatHistory, hasLength(2));
    expect(backup.chatHistory.last.turn?.reply, '这个月支出 18.50 元');
    expect(backup.chatHistory.last.turn?.usedTools, ['query_ledger']);
    expect(backup.modelCatalog['zhipu|https://example.com/v1'], ['glm-4.5', 'glm-4.6']);
    expect(backup.budgetFen, 180000);
    expect(utf8.decode(await exportFixture(source)), isNot(contains('sk-secret')));
  });

  test('restore replaces assistant faqs skills history and model cache', () async {
    final source = await sourceFixture();
    final backup = codec.decode(await exportFixture(source)).requireValue;

    final target = await sourceFixture();
    await target.assistant.save(const AssistantProfile(name: '本地助手'));
    await target.faqs.save(const [ChatFaq(id: 'faq_local', text: '本地问题', sortOrder: 1)]);
    await target.skills.saveDisabledIds({'inbox'});
    await target.history.save(const [ChatMessage(role: ChatRole.user, content: '旧对话')]);
    await target.catalog.clear();

    final restored = await RestoreLedgerBackup(
      repository: target.repo,
      budgetStore: target.budget,
      settingsStore: target.settings,
      assistantStore: target.assistant,
      faqStore: target.faqs,
      skillStore: target.skills,
      historyStore: target.history,
      catalogCache: target.catalog,
    ).call(backup);

    expect(restored.isSuccess, isTrue);
    expect((await target.assistant.load()).name, '阿账');
    expect((await target.faqs.load()).map((item) => item.id), ['faq_custom', 'faq_assets']);
    expect(await target.skills.loadDisabledIds(), {'analysis', 'annual_bills'});
    expect((await target.history.load()).first.content, '这个月花了多少');
    expect(
      await target.catalog.load(vendorId: 'zhipu', baseUrl: 'https://example.com/v1'),
      ['glm-4.5', 'glm-4.6'],
    );
    expect((await target.settings.load()).apiKey, 'sk-secret');
  });

  test('empty app data in a full backup clears target chat state', () async {
    final source = await sourceFixture();
    await source.faqs.save(const []);
    await source.history.clear();
    await source.skills.saveDisabledIds({});
    await source.catalog.clear();
    await source.assistant.save(AssistantProfile.defaults);
    final backup = codec.decode(await exportFixture(source)).requireValue;

    final target = await sourceFixture();
    final restored = await RestoreLedgerBackup(
      repository: target.repo,
      budgetStore: target.budget,
      settingsStore: target.settings,
      assistantStore: target.assistant,
      faqStore: target.faqs,
      skillStore: target.skills,
      historyStore: target.history,
      catalogCache: target.catalog,
    ).call(backup);

    expect(restored.isSuccess, isTrue);
    expect((await target.assistant.load()).name, AssistantProfile.defaultName);
    expect(await target.faqs.load(), isEmpty);
    expect(await target.skills.loadDisabledIds(), isEmpty);
    expect(await target.history.load(), isEmpty);
    expect(await target.catalog.dump(), isEmpty);
  });

  test('rejects malformed app data instead of silently dropping it', () async {
    final json = decodeMap(await exportFixture(await sourceFixture()));

    Map<String, Object?> clone() => decodeMap(utf8.encode(jsonEncode(json)));

    final badFaqs = clone();
    badFaqs['chatFaqs'] = 'broken';
    expect(codec.decode(resign(badFaqs)).failure.message, contains('常见问题'));

    final longFaq = clone();
    longFaq['chatFaqs'] = [
      {'id': 'faq_long', 'text': '这是一条超过四十个字的常见问题这是一条超过四十个字的常见问题这是一条超过四十个字啊', 'sortOrder': 1},
    ];
    expect(codec.decode(resign(longFaq)).failure.message, contains('常见问题'));

    final duplicateFaq = clone();
    duplicateFaq['chatFaqs'] = [
      {'id': 'faq_custom', 'text': '问题一', 'sortOrder': 1},
      {'id': 'faq_custom', 'text': '问题二', 'sortOrder': 2},
    ];
    expect(codec.decode(resign(duplicateFaq)).failure.message, contains('常见问题'));

    final longName = clone();
    longName['assistantName'] = '这是一个超过十二个字的助手名字啊';
    expect(codec.decode(resign(longName)).failure.message, contains('助手名字'));

    final badSkills = clone();
    badSkills['disabledSkillIds'] = 'analysis';
    expect(codec.decode(resign(badSkills)).failure.message, contains('技能'));

    final badHistory = clone();
    badHistory['chatHistory'] = 'broken';
    expect(codec.decode(resign(badHistory)).isFailure, isTrue);
    expect(codec.decode(resign(badHistory)).failure.message, contains('聊天'));

    final badHistoryItem = clone();
    badHistoryItem['chatHistory'] = [
      {'role': 'user', 'content': '还在'},
      'broken',
    ];
    expect(codec.decode(resign(badHistoryItem)).failure.message, contains('聊天'));

    final badHistoryRole = clone();
    badHistoryRole['chatHistory'] = [
      {'role': 'system', 'content': '系统提示'},
    ];
    expect(codec.decode(resign(badHistoryRole)).failure.message, contains('聊天'));

    final badCatalog = clone();
    badCatalog['modelCatalog'] = ['glm-4.5'];
    expect(codec.decode(resign(badCatalog)).failure.message, contains('模型列表'));

    final partial = clone();
    partial.remove('chatHistory');
    expect(codec.decode(resign(partial)).failure.message, contains('不完整'));
  });

  test('failed app data restore rolls back ledger and chat state', () async {
    final source = await sourceFixture();
    final backup = codec.decode(await exportFixture(source)).requireValue;

    final target = await sourceFixture();
    await target.assistant.save(const AssistantProfile(name: '本地助手'));
    await target.faqs.save(const [ChatFaq(id: 'faq_local', text: '本地问题', sortOrder: 1)]);
    await target.history.save(const [ChatMessage(role: ChatRole.user, content: '旧对话')]);

    final restored = await RestoreLedgerBackup(
      repository: target.repo,
      budgetStore: target.budget,
      settingsStore: target.settings,
      assistantStore: target.assistant,
      faqStore: _FailOnceFaqStore(target.faqs),
      skillStore: target.skills,
      historyStore: target.history,
      catalogCache: target.catalog,
    ).call(backup);

    expect(restored.isFailure, isTrue);
    expect((await target.assistant.load()).name, '本地助手');
    expect((await target.faqs.load()).single.text, '本地问题');
    expect((await target.history.load()).single.content, '旧对话');
  });

  test('legacy backup without app data keys still decodes', () async {
    final json = decodeMap(await exportFixture(await sourceFixture()));
    json.remove('assistantName');
    json.remove('chatFaqs');
    json.remove('disabledSkillIds');
    json.remove('chatHistory');
    json.remove('modelCatalog');
    final decoded = codec.decode(resign(json));
    expect(decoded.isSuccess, isTrue);
    expect(decoded.requireValue.includesAppData, isFalse);
  });

  testWidgets('migration preview and restore refresh assistant name', (tester) async {
    final source = await sourceFixture();
    final bytes = await exportFixture(source);
    final target = await sourceFixture();
    await target.assistant.save(const AssistantProfile(name: '本地助手'));
    await target.settings.save(
      const ModelSettings(
        enabled: true,
        baseUrl: 'https://example.com/v1',
        apiKey: 'keep-me',
        model: 'glm-4.5',
        vendorId: 'zhipu',
      ),
    );

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(target.repo),
          budgetStoreProvider.overrideWithValue(target.budget),
          modelSettingsStoreProvider.overrideWithValue(target.settings),
          assistantProfileStoreProvider.overrideWithValue(target.assistant),
          chatFaqStoreProvider.overrideWithValue(target.faqs),
          chatSkillStoreProvider.overrideWithValue(target.skills),
          chatHistoryStoreProvider.overrideWithValue(target.history),
          modelCatalogCacheProvider.overrideWithValue(target.catalog),
          backupFilePickerProvider.overrideWithValue(_FakeBackupPicker(bytes)),
          clockProvider.overrideWithValue(clock),
          recurringRuleRepositoryProvider.overrideWithValue(InMemoryRecurringRuleRepository()),
          categoryBudgetStoreProvider.overrideWithValue(InMemoryCategoryBudgetStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const MigrationPage()),
                  );
                },
                child: const Text('打开迁移'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开迁移'));
    await tester.pumpAndSettle();
    expect(find.textContaining('助手、聊天记录'), findsOneWidget);

    await tester.tap(find.text('选择备份文件'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('恢复这份备份'), 200);
    expect(find.textContaining('助手 阿账'), findsOneWidget);
    await tester.tap(find.text('恢复这份备份'));
    await tester.pumpAndSettle();
    expect(find.textContaining('助手、聊天记录'), findsWidgets);
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();

    expect(find.text('备份已恢复'), findsOneWidget);
    expect((await target.assistant.load()).name, '阿账');
    expect((await target.faqs.load()).first.text, '今天午饭花了多少');
    expect(await target.skills.loadDisabledIds(), {'analysis', 'annual_bills'});
    expect((await target.history.load()), hasLength(2));
  });
}

class _AppFixture {
  _AppFixture({
    required this.repo,
    required this.assistant,
    required this.faqs,
    required this.skills,
    required this.history,
    required this.catalog,
    required this.settings,
    required this.budget,
  });

  final InMemoryLedgerRepository repo;
  final InMemoryAssistantProfileStore assistant;
  final InMemoryChatFaqStore faqs;
  final InMemoryChatSkillStore skills;
  final InMemoryChatHistoryStore history;
  final InMemoryModelCatalogCache catalog;
  final InMemoryModelSettingsStore settings;
  final InMemoryBudgetStore budget;
}

class _FakeBackupPicker implements BackupFilePicker {
  _FakeBackupPicker(this.bytes);

  final List<int> bytes;

  @override
  Future<PickedBackupFile?> pick() async {
    return PickedBackupFile(name: 'full-backup.json', bytes: bytes);
  }
}

class _FailOnceFaqStore implements ChatFaqStore {
  _FailOnceFaqStore(this._inner);

  final ChatFaqStore _inner;
  var _saves = 0;

  @override
  Future<List<ChatFaq>> load() => _inner.load();

  @override
  Future<void> save(List<ChatFaq> faqs) async {
    _saves += 1;
    if (_saves == 1) {
      throw StateError('faq save failed');
    }
    await _inner.save(faqs);
  }
}

