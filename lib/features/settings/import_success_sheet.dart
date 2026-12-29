import 'package:flutter/material.dart';

import '../../app/widgets/app_overlays.dart';

enum ImportSuccessAction { view, undo, done }

Future<ImportSuccessAction?> showImportSuccessSheet({
  required BuildContext context,
  required int imported,
  required int skipped,
}) {
  return showAppBottomSheet<ImportSuccessAction>(
    context: context,
    builder: (context) => AppSheetScaffold(
      title: '导入完成',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('已导入 $imported 笔，跳过 $skipped 笔'),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, ImportSuccessAction.view),
              child: const Text('查看本次导入'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context, ImportSuccessAction.undo),
              child: const Text('撤销本次导入'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context, ImportSuccessAction.done),
            child: const Text('完成'),
          ),
        ],
      ),
    ),
  );
}
