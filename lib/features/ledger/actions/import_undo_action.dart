import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../app/widgets/app_toast.dart';
import '../../../application/ledger/undo_import_batch.dart';
import '../../../domain/ledger/entities/import_batch.dart';
import '../widgets/import_undo_dialog.dart';

class ImportUndoCoordinator {
  const ImportUndoCoordinator();

  Future<bool> undo({
    required BuildContext context,
    required WidgetRef ref,
    required ImportBatchSnapshot snapshot,
  }) async {
    if (snapshot.status == ImportBatchStatus.undone) {
      showAppToast(context, '这次导入已经撤销过了');
      return false;
    }
    final choice = await showImportUndoDialog(context: context, snapshot: snapshot);
    if (choice == null || !context.mounted) return false;
    final result = await ref.read(undoImportBatchProvider).call(
          UndoImportBatchCommand(
            batchId: snapshot.batch.id,
            includeModified: choice.includeModified,
          ),
        );
    if (!context.mounted) return false;
    if (result.isFailure) {
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return false;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    final value = result.requireValue;
    final kept = value.keptModified;
    showAppToast(
      context,
      kept > 0 ? '已撤销 ${value.deleted.length} 笔，保留已修改 $kept 笔' : '已撤销本次导入',
      tone: AppToastTone.success,
    );
    return true;
  }
}
