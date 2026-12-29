import 'dart:convert';

import '../../../core/result/result.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/migration/auto_backup.dart';
import '../../migration/auto_backup_commands.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class AutoBackupSkill implements ChatSkillPlugin {
  AutoBackupSkill({
    required AutoBackupStore store,
    required LocalBackupArchive archive,
    required SaveAutoBackupSettings saveSettings,
    required RunAutoBackup runBackup,
  })  : _store = store,
        _archive = archive,
        _saveSettings = saveSettings,
        _runBackup = runBackup;

  final AutoBackupStore _store;
  final LocalBackupArchive _archive;
  final SaveAutoBackupSettings _saveSettings;
  final RunAutoBackup _runBackup;

  @override
  ChatSkill get skill => ChatSkillCatalog.autoBackup;

  @override
  List<ChatToolPlugin> get tools => [
        _QueryAutoBackupTool(this),
        _SaveAutoBackupSettingsTool(this),
        _RunAutoBackupTool(this),
      ];
}

class _QueryAutoBackupTool implements ChatToolPlugin {
  _QueryAutoBackupTool(this._skill);

  final AutoBackupSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_auto_backup',
        title: '查看自动备份',
        skillId: ChatSkillCatalog.autoBackup.id,
        description: '查看自动备份是否开启、间隔、上次备份时间和本机备份文件。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final settings = await _skill._store.load();
    final files = await _skill._archive.list();
    return ChatToolOutcome(
      content: jsonEncode({
        'enabled': settings.enabled,
        'intervalDays': settings.intervalDays,
        'keepCount': settings.keepCount,
        'lastBackupAt': settings.lastBackupAt?.toIso8601String(),
        'files': [
          for (final file in files.take(5))
            {
              'fileName': file.fileName,
              'createdAt': file.createdAt.toIso8601String(),
              'bytes': file.bytes,
            },
        ],
      }),
    );
  }
}

class _SaveAutoBackupSettingsTool implements ChatToolPlugin {
  _SaveAutoBackupSettingsTool(this._skill);

  final AutoBackupSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'save_auto_backup_settings',
        title: '设置自动备份',
        skillId: ChatSkillCatalog.autoBackup.id,
        description: '开启或关闭自动备份，也可以改间隔天数。会立即写入。',
        parameters: objectSchema(
          properties: {
            'enabled': stringProp('true 开启，false 关闭'),
            'intervalDays': {'type': 'integer', 'description': '备份间隔天数，1 到 30'},
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final current = await _skill._store.load();
    final enabled = parsed.flag('enabled') ?? current.enabled;
    final intervalDays = parsed.integer('intervalDays') ?? current.intervalDays;
    final saved = await _skill._saveSettings.call(enabled: enabled, intervalDays: intervalDays);
    if (saved is Failure<AutoBackupSettings>) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final next = saved.requireValue;
    return ChatToolOutcome(
      mutatedSettings: true,
      content: jsonEncode({
        'ok': true,
        'enabled': next.enabled,
        'intervalDays': next.intervalDays,
        'message': next.enabled ? '已开启自动备份，每 ${next.intervalDays} 天备份一次' : '已关闭自动备份',
      }),
    );
  }
}

class _RunAutoBackupTool implements ChatToolPlugin {
  _RunAutoBackupTool(this._skill);

  final AutoBackupSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'run_auto_backup',
        title: '立即备份',
        skillId: ChatSkillCatalog.autoBackup.id,
        description: '立刻把账本备份到本机。会立即执行。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final backed = await _skill._runBackup.call(force: true);
    if (backed is Failure<LocalBackupFile>) {
      return ChatToolOutcome(content: backed.failure.message);
    }
    final file = backed.requireValue;
    return ChatToolOutcome(
      mutatedSettings: true,
      content: jsonEncode({
        'ok': true,
        'fileName': file.fileName,
        'bytes': file.bytes,
        'message': '已备份到本机 ${file.fileName}',
      }),
    );
  }
}
