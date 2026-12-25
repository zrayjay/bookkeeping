import 'dart:convert';

import '../../../core/result/result.dart';
import '../../../domain/chat/entities/assistant_profile.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/chat/ports/assistant_profile_store.dart';
import '../assistant_profile_commands.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class AssistantSkill implements ChatSkillPlugin {
  AssistantSkill({
    required AssistantProfileStore store,
    required SaveAssistantName saveName,
  })  : _store = store,
        _saveName = saveName;

  final AssistantProfileStore _store;
  final SaveAssistantName _saveName;

  @override
  ChatSkill get skill => ChatSkillCatalog.assistant;

  @override
  List<ChatToolPlugin> get tools => [
        _GetAssistantNameTool(_store),
        _RenameAssistantTool(_saveName),
        _ResetAssistantNameTool(),
      ];
}

class _GetAssistantNameTool implements ChatToolPlugin {
  _GetAssistantNameTool(this._store);

  final AssistantProfileStore _store;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'get_assistant_name',
        title: '查看助手名字',
        skillId: ChatSkillCatalog.assistant.id,
        description: '查看当前助手名字。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final profile = await _store.load();
    return ChatToolOutcome(content: jsonEncode({'name': profile.name}));
  }
}

class _RenameAssistantTool implements ChatToolPlugin {
  _RenameAssistantTool(this._saveName);

  final SaveAssistantName _saveName;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'rename_assistant',
        title: '修改助手名字',
        skillId: ChatSkillCatalog.assistant.id,
        description: '修改助手名字。最多 12 个字。',
        parameters: objectSchema(
          required: ['name'],
          properties: {'name': stringProp('新的助手名字')},
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final saved = await _saveName.call(ChatToolArgs(args).string('name'));
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    return ChatToolOutcome(
      mutatedSettings: true,
      content: jsonEncode({'ok': true, 'name': saved.requireValue.name}),
    );
  }
}

class _ResetAssistantNameTool implements ChatToolPlugin {
  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'reset_assistant_name',
        title: '恢复默认助手名字',
        skillId: ChatSkillCatalog.assistant.id,
        description: '申请把助手名字恢复成默认的「${AssistantProfile.defaultName}」。真正恢复要等用户在聊天里确认。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.resetAssistantName,
        title: '确认恢复默认助手名字？',
        detail: '会改回 ${AssistantProfile.defaultName}',
        payload: const {},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'message': '恢复默认名字前需要用户确认，当前名字还在。',
      }),
    );
  }
}
