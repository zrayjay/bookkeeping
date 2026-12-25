import 'dart:convert';

import '../../core/result/result.dart';
import '../../domain/chat/entities/chat_action.dart';
import '../../domain/chat/entities/chat_skill.dart';
import '../../domain/chat/entities/chat_tool.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/chat/parsers/chat_action_parser.dart';
import 'chat_reply.dart';
import 'ledger_chat_query.dart';
import 'skills/chat_skill_registry.dart';

class ChatLegacyActions {
  ChatLegacyActions({
    required ChatSkillRegistry registry,
    required LedgerChatQuery query,
  })  : _registry = registry,
        _query = query;

  final ChatSkillRegistry _registry;
  final LedgerChatQuery _query;

  Future<Result<ChatTurn>> run(String raw, Set<String> enabled) async {
    final action = ChatActionParser.parse(raw);
    switch (action.intent) {
      case ChatIntent.query:
        if (!enabled.contains(ChatSkillCatalog.ledgerQuery.id)) {
          return Success(
            ChatTurn(reply: action.reply.isEmpty ? '账本查询技能已关闭。' : action.reply),
          );
        }
        final spec = action.query ?? const ChatQuerySpec();
        final bounds = _query.amountBounds(spec);
        if (bounds.error != null) {
          return Success(ChatTurn(reply: bounds.error!));
        }
        final query = await _query.run(spec);
        return Success(
          ChatTurn(
            reply: ChatReply.plainText(action.reply),
            query: query,
            usedTools: const ['query_ledger'],
          ),
        );
      case ChatIntent.record:
        if (!enabled.contains(ChatSkillCatalog.ledgerRecord.id)) {
          return Success(
            ChatTurn(reply: action.reply.isEmpty ? '文字记账技能已关闭。' : action.reply),
          );
        }
        return _record(action);
      case ChatIntent.chat:
        return Success(
          ChatTurn(reply: ChatReply.safe(action.reply, mutated: false)),
        );
    }
  }

  Future<Result<ChatTurn>> _record(ChatAction action) async {
    final spec = action.record;
    if (spec == null) {
      return Success(
        ChatTurn(reply: action.reply.isEmpty ? '请补充金额后再记一笔。' : action.reply),
      );
    }
    final outcome = await _registry.execute(
      call: ChatToolCall(
        id: 'legacy-record',
        name: 'record_entry',
        arguments: jsonEncode({
          'type': spec.type.name,
          'amountYuan': spec.amountYuan,
          'merchant': spec.merchant,
          'category': spec.category,
          'account': spec.account,
          'counterAccount': spec.counterAccount,
          if (spec.occurredAt != null)
            'occurredAt': spec.occurredAt!.toIso8601String(),
          'note': spec.note,
        }),
      ),
      enabledIds: {ChatSkillCatalog.ledgerRecord.id},
    );
    if (outcome.recorded == null) {
      return Success(
        ChatTurn(reply: action.reply.isEmpty ? outcome.content : action.reply),
      );
    }
    return Success(
      ChatTurn(
        reply: action.reply.isEmpty
            ? '已记入 ${outcome.recorded!.amount.formatYuan()} · ${outcome.recorded!.merchant}'
            : action.reply,
        recorded: outcome.recorded,
        usedTools: const ['record_entry'],
        mutatedLedger: true,
        recordAction: ChatRecordAction.created,
      ),
    );
  }
}
