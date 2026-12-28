import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/app_overlays.dart';
import '../../../domain/ledger/entities/import_batch.dart';

class ImportUndoChoice {
  const ImportUndoChoice({required this.includeModified});

  final bool includeModified;
}

Future<ImportUndoChoice?> showImportUndoDialog({
  required BuildContext context,
  required ImportBatchSnapshot snapshot,
}) {
  return showAppDialog<ImportUndoChoice>(
    context: context,
    builder: (context) => _ImportUndoDialog(snapshot: snapshot),
  );
}

class _ImportUndoDialog extends StatefulWidget {
  const _ImportUndoDialog({required this.snapshot});

  final ImportBatchSnapshot snapshot;

  @override
  State<_ImportUndoDialog> createState() => _ImportUndoDialogState();
}

class _ImportUndoDialogState extends State<_ImportUndoDialog> {
  bool _includeModified = false;

  @override
  Widget build(BuildContext context) {
    final unmodified = widget.snapshot.remainingCount - widget.snapshot.modifiedCount;
    final canConfirm = unmodified > 0 || _includeModified;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Material(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '撤销本次导入？',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.snapshot.modifiedCount > 0
                        ? '将删除未改动的 $unmodified 笔。已修改 ${widget.snapshot.modifiedCount} 笔默认保留。'
                        : '将删除这批还在账本中的 ${widget.snapshot.remainingCount} 笔。',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, height: 1.45, color: AppTheme.secondary),
                  ),
                  if (widget.snapshot.modifiedCount > 0) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _includeModified,
                      onChanged: (value) => setState(() => _includeModified = value ?? false),
                      title: const Text('连已修改的一起删除'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: AppOverlayButton(
                          label: '取消',
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppOverlayButton(
                          label: '撤销',
                          filled: true,
                          destructive: true,
                          onPressed: canConfirm
                              ? () => Navigator.pop(
                                    context,
                                    ImportUndoChoice(includeModified: _includeModified),
                                  )
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
