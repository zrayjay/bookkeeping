import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';
import '../../../domain/capture/entities/capture_draft.dart';

class ChatToolOutcome {
  const ChatToolOutcome({
    required this.content,
    this.query,
    this.recorded,
    this.draft,
    this.assets,
    this.budget,
    this.compare,
    this.analysis,
    this.annualBill,
    this.pending,
    this.export,
    this.mutatedLedger = false,
    this.mutatedSettings = false,
    this.recordAction,
  });

  final String content;
  final ChatQueryResult? query;
  final LedgerTransaction? recorded;
  final CaptureDraft? draft;
  final ChatAssetResult? assets;
  final ChatBudgetResult? budget;
  final ChatCompareResult? compare;
  final ChatAnalysisResult? analysis;
  final ChatAnnualBillResult? annualBill;
  final ChatPendingAction? pending;
  final ChatExportResult? export;
  final bool mutatedLedger;
  final bool mutatedSettings;
  final ChatRecordAction? recordAction;
}

abstract class ChatToolPlugin {
  ChatToolSpec get spec;

  Future<ChatToolOutcome> execute(Map<String, dynamic> args);
}

abstract class ChatSkillPlugin {
  ChatSkill get skill;

  List<ChatToolPlugin> get tools;
}
