import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../domain/chat/chat_history_codec.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/entities/chat_completion.dart';
import '../../domain/chat/entities/chat_message.dart';
import '../../domain/chat/entities/chat_skill.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/chat/ports/assistant_profile_store.dart';
import '../../domain/chat/ports/chat_skill_store.dart';
import '../../domain/chat/ports/model_chat_client.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../capture/capture_batch.dart';
import '../capture/capture_commands.dart';
import 'chat_image_record.dart';
import 'chat_legacy_actions.dart';
import 'chat_pending_executor.dart';
import 'chat_prompt.dart';
import 'chat_reply.dart';
import 'ledger_chat_query.dart';
import 'skills/chat_skill_plugin.dart';
import 'skills/chat_skill_registry.dart';

class ChatWithLedger {
  ChatWithLedger({
    required LedgerRepository repository,
    required ModelSettingsStore settingsStore,
    required ModelChatClient chatClient,
    required ChatSkillRegistry registry,
    required ChatSkillStore skillStore,
    required IngestCapture ingestCapture,
    required ChatPendingExecutor pendingExecutor,
    required Clock clock,
    AssistantProfileStore? profileStore,
    IngestCaptureBatch? ingestCaptureBatch,
  }) : _repository = repository,
       _settingsStore = settingsStore,
       _chatClient = chatClient,
       _registry = registry,
       _skillStore = skillStore,
       _pendingExecutor = pendingExecutor,
       _profileStore = profileStore,
       _prompt = ChatPromptBuilder(
         repository: repository,
         registry: registry,
         clock: clock,
       ),
       _legacy = ChatLegacyActions(
         registry: registry,
         query: LedgerChatQuery(repository, clock),
       ),
       _images = ChatImageRecorder(
         ingestCapture: ingestCapture,
         ingestCaptureBatch:
             ingestCaptureBatch ?? IngestCaptureBatch(ingestCapture),
         clock: clock,
       );

  final LedgerRepository _repository;
  final ModelSettingsStore _settingsStore;
  final ModelChatClient _chatClient;
  final ChatSkillRegistry _registry;
  final ChatSkillStore _skillStore;
  final ChatPendingExecutor _pendingExecutor;
  final AssistantProfileStore? _profileStore;
  final ChatPromptBuilder _prompt;
  final ChatLegacyActions _legacy;
  final ChatImageRecorder _images;

  static const _maxRounds = 4;
  static const _maxToolsPerRound = 8;

  Future<Result<ChatTurn>> call({
    required List<ChatMessage> history,
    required String question,
    String? imagePath,
    List<String> imagePaths = const [],
    CaptureSourceType imageSource = CaptureSourceType.gallery,
  }) async {
    final settings = await _settingsStore.load();
    if (!settings.isReady) {
      return const Failure(AppFailure(FailureCode.modelFailed, '请先开启并配置模型识别'));
    }

    final text = question.trim();
    final images = _normalizeImages(imagePath, imagePaths);
    if (text.isEmpty && images.isEmpty) {
      return const Failure(
        AppFailure(FailureCode.invalidEntry, '请先输入要问的内容，或选择图片'),
      );
    }

    await _repository.ensureSeeded();
    final enabled = _registry.enabledIds(await _skillStore.loadDisabledIds());

    if (images.isNotEmpty) {
      if (!enabled.contains(ChatSkillCatalog.imageRecord.id)) {
        return const Failure(AppFailure(FailureCode.invalidEntry, '图片记账技能已关闭'));
      }
      return _images.record(
        imagePaths: images,
        note: text,
        imageSource: imageSource,
      );
    }

    final tools = _registry.toolsFor(enabled);
    final profile = await _profileStore?.load() ?? AssistantProfile.defaults;
    final messages = <ChatMessage>[
      ChatMessage(
        role: ChatRole.system,
        content: await _prompt.systemMessage(profile: profile, enabled: enabled),
      ),
      ...ChatHistoryCodec.modelContext(history).map(ChatReply.historyForModel),
      ChatMessage(role: ChatRole.user, content: text),
    ];

    ChatQueryResult? query;
    LedgerTransaction? recorded;
    CaptureDraft? draft;
    ChatAssetResult? assets;
    ChatBudgetResult? budget;
    ChatCompareResult? compare;
    ChatAnalysisResult? analysis;
    ChatAnnualBillResult? annualBill;
    ChatPendingAction? pending;
    ChatExportResult? export;
    ChatRecordAction? recordAction;
    final usedTools = <String>[];
    var mutated = false;
    var mutatedSettings = false;

    ChatTurn collected(String reply) {
      return ChatTurn(
        reply: ChatReply.safe(
          reply,
          mutated: mutated || mutatedSettings,
          pending: pending,
          recorded: recorded,
        ),
        query: query,
        recorded: recorded,
        draft: draft,
        assets: assets,
        budget: budget,
        compare: compare,
        analysis: analysis,
        annualBill: annualBill,
        pending: pending,
        export: export,
        usedTools: usedTools,
        mutatedLedger: mutated,
        mutatedSettings: mutatedSettings,
        recordAction: recordAction,
      );
    }

    for (var round = 0; round < _maxRounds; round++) {
      final completed = await _chatClient.complete(messages, tools: tools);
      if (completed is Failure<ChatCompletion>) {
        if (usedTools.isEmpty) {
          return Failure(completed.failure);
        }
        return Success(collected(completed.failure.message));
      }
      final completion = completed.requireValue;
      if (!completion.hasToolCalls) {
        if (round == 0) {
          return _legacy.run(completion.content, enabled);
        }
        final reply = completion.content.trim().isEmpty
            ? '已根据账本处理完成。'
            : completion.content;
        return Success(collected(reply));
      }

      messages.add(
        ChatMessage(
          role: ChatRole.assistant,
          content: completion.content,
          toolCalls: completion.toolCalls,
        ),
      );
      var executed = 0;
      for (final call in completion.toolCalls) {
        usedTools.add(call.name);
        final outcome = executed >= _maxToolsPerRound
            ? const ChatToolOutcome(content: '本轮工具调用过多，这个请求没有执行。')
            : await _registry.execute(call: call, enabledIds: enabled);
        executed += 1;
        query = outcome.query ?? query;
        recorded = outcome.recorded ?? recorded;
        draft = outcome.draft ?? draft;
        assets = outcome.assets ?? assets;
        budget = outcome.budget ?? budget;
        compare = outcome.compare ?? compare;
        analysis = outcome.analysis ?? analysis;
        annualBill = outcome.annualBill ?? annualBill;
        pending = outcome.pending ?? pending;
        export = outcome.export ?? export;
        recordAction = outcome.recordAction ?? recordAction;
        mutated = mutated || outcome.mutatedLedger;
        mutatedSettings = mutatedSettings || outcome.mutatedSettings;
        messages.add(
          ChatMessage(
            role: ChatRole.tool,
            content: outcome.content,
            toolCallId: call.id,
            name: call.name,
          ),
        );
      }
    }

    final summarized = await _chatClient.complete(messages);
    if (summarized is Failure<ChatCompletion>) {
      return Success(collected(summarized.failure.message));
    }
    final reply = summarized.requireValue.content.trim();
    return Success(collected(reply.isEmpty ? '已根据账本处理完成。' : reply));
  }

  Future<Result<ChatTurn>> confirmPending(ChatPendingAction pending) {
    return _pendingExecutor.confirm(pending);
  }

  ChatTurn cancelPending(ChatPendingAction pending) {
    return ChatTurn(reply: '已取消：${pending.title.replaceAll('？', '')}');
  }

  List<String> _normalizeImages(String? imagePath, List<String> imagePaths) {
    final paths = <String>[
      for (final path in imagePaths)
        if (path.trim().isNotEmpty) path.trim(),
    ];
    final single = imagePath?.trim() ?? '';
    if (paths.isEmpty && single.isNotEmpty) {
      paths.add(single);
    }
    return paths;
  }
}
