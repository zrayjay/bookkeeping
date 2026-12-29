import 'dart:convert';

import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/import_batch.dart';
import '../../ledger/undo_import_batch.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class ImportHistorySkill implements ChatSkillPlugin {
  ImportHistorySkill({
    required ListImportBatchSnapshots listBatches,
    required GetImportBatchSnapshot getBatch,
  })  : _listBatches = listBatches,
        _getBatch = getBatch;

  final ListImportBatchSnapshots _listBatches;
  final GetImportBatchSnapshot _getBatch;

  @override
  ChatSkill get skill => ChatSkillCatalog.importHistory;

  @override
  List<ChatToolPlugin> get tools => [
        _ListImportBatchesTool(this),
        _UndoImportBatchTool(this),
      ];
}

class _ListImportBatchesTool implements ChatToolPlugin {
  _ListImportBatchesTool(this._skill);

  final ImportHistorySkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_import_batches',
        title: '列出导入记录',
        skillId: ChatSkillCatalog.importHistory.id,
        description: '列出每次导入的文件名、笔数、剩余账单和是否还能撤销。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final batches = await _skill._listBatches.call();
    return ChatToolOutcome(
      content: jsonEncode({
        'count': batches.length,
        'batches': [for (final item in batches) _batchJson(item)],
      }),
    );
  }
}

class _UndoImportBatchTool implements ChatToolPlugin {
  _UndoImportBatchTool(this._skill);

  final ImportHistorySkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'undo_import_batch',
        title: '撤销导入',
        skillId: ChatSkillCatalog.importHistory.id,
        description: '申请撤销一次导入。默认只删除还没改过的账单。真正执行要等用户确认。',
        parameters: objectSchema(
          properties: {
            'id': stringProp('导入记录 id'),
            'fileName': stringProp('导入文件名，用于定位'),
            'includeModified': stringProp('是否连已修改的账单一起撤销，默认否'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final lookup = await _skill._lookupBatch(parsed.string('id'), parsed.string('fileName'));
    if (lookup.error != null) {
      return ChatToolOutcome(content: lookup.error!);
    }
    final snapshot = lookup.snapshot!;
    if (snapshot.batch.undone || snapshot.remainingCount == 0) {
      return const ChatToolOutcome(content: '这次导入已经撤销过了');
    }
    final includeModified = parsed.flag('includeModified') ?? false;
    if (!includeModified && snapshot.remainingCount == snapshot.modifiedCount) {
      return const ChatToolOutcome(content: '这批账单都已修改，请勾选后再撤销');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.undoImport,
        title: '确认撤销这次导入？',
        detail: includeModified
            ? '将撤销 ${snapshot.batch.fileName}，包括已修改的账单'
            : '将撤销 ${snapshot.batch.fileName} 里还没改过的账单',
        payload: {
          'id': snapshot.batch.id,
          'includeModified': includeModified ? 'true' : 'false',
        },
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'fileName': snapshot.batch.fileName,
        'message': '撤销导入前需要用户确认，账本还没有改。',
      }),
    );
  }
}

extension on ImportHistorySkill {
  Future<_BatchLookup> _lookupBatch(String id, String fileName) async {
    if (id.trim().isNotEmpty) {
      final snapshot = await _getBatch.call(id.trim());
      if (snapshot == null) {
        return const _BatchLookup(error: '没有找到这次导入');
      }
      return _BatchLookup(snapshot: snapshot);
    }
    final text = fileName.trim();
    if (text.isEmpty) {
      return const _BatchLookup(error: '请指定导入记录');
    }
    final batches = await _listBatches.call();
    final exact = [for (final item in batches) if (item.batch.fileName == text) item];
    if (exact.length == 1) return _BatchLookup(snapshot: exact.first);
    if (exact.length > 1) {
      return const _BatchLookup(error: '找到多条导入记录，请说明完整文件名或 id');
    }
    final fuzzy = [
      for (final item in batches)
        if (item.batch.fileName.contains(text) || text.contains(item.batch.fileName)) item,
    ];
    if (fuzzy.length == 1) return _BatchLookup(snapshot: fuzzy.first);
    if (fuzzy.length > 1) {
      return const _BatchLookup(error: '找到多条导入记录，请说明完整文件名或 id');
    }
    return const _BatchLookup(error: '没有找到这次导入');
  }
}

class _BatchLookup {
  const _BatchLookup({this.snapshot, this.error});

  final ImportBatchSnapshot? snapshot;
  final String? error;
}

Map<String, dynamic> _batchJson(ImportBatchSnapshot item) {
  return {
    'id': item.batch.id,
    'fileName': item.batch.fileName,
    'source': item.batch.sourceLabel,
    'importedCount': item.batch.importedCount,
    'remainingCount': item.remainingCount,
    'modifiedCount': item.modifiedCount,
    'status': item.status.name,
    'createdAt': item.batch.createdAt.toIso8601String(),
  };
}
