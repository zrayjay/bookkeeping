import 'dart:convert';

import '../../../core/result/result.dart';
import '../../../core/time/clock.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../ledger/export_ledger_csv.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class ExportSkill implements ChatSkillPlugin {
  ExportSkill({
    required ExportLedgerCsv exporter,
    required Clock clock,
  })  : _exporter = exporter,
        _clock = clock;

  final ExportLedgerCsv _exporter;
  final Clock _clock;

  @override
  ChatSkill get skill => ChatSkillCatalog.exportCsv;

  @override
  List<ChatToolPlugin> get tools => [_ExportLedgerCsvTool(this)];
}

class _ExportLedgerCsvTool implements ChatToolPlugin {
  _ExportLedgerCsvTool(this._skill);

  final ExportSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'export_ledger_csv',
        title: '导出流水',
        skillId: ChatSkillCatalog.exportCsv.id,
        description: '把当前账本流水导出成 CSV。导出成功后由应用弹出分享。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final exported = await _skill._exporter.call();
    if (exported is Failure<List<int>>) {
      return ChatToolOutcome(content: exported.failure.message);
    }
    final fileName = _skill._exporter.fileName(_skill._clock.now());
    return ChatToolOutcome(
      export: ChatExportResult(fileName: fileName, bytes: exported.requireValue),
      content: jsonEncode({
        'ok': true,
        'fileName': fileName,
        'bytes': exported.requireValue.length,
        'message': '流水已导出，接下来会打开分享。',
      }),
    );
  }
}
