import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_widgets.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/entities/import_batch.dart';
import 'actions/import_undo_action.dart';
import 'ledger_manage_page.dart';

class ImportHistoryPage extends ConsumerWidget {
  const ImportHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshots = ref.watch(importBatchSnapshotsProvider);
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('导入记录')),
      body: snapshots.when(
        loading: () => const SkeletonList(),
        error: (error, _) => AppError(
          message: '$error',
          onRetry: () => ref.invalidate(importBatchSnapshotsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return ListView(
              children: const [
                SizedBox(height: 48),
                EmptyState(
                  icon: Icons.upload_file_outlined,
                  title: '还没有导入记录',
                  message: '新的微信、支付宝或模板导入会出现在这里。',
                ),
              ],
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _ImportBatchCard(snapshot: items[index]),
          );
        },
      ),
    );
  }
}

class _ImportBatchCard extends ConsumerWidget {
  const _ImportBatchCard({required this.snapshot});

  final ImportBatchSnapshot snapshot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batch = snapshot.batch;
    final status = switch (snapshot.status) {
      ImportBatchStatus.undoable => '可撤销',
      ImportBatchStatus.undone => '已撤销',
      ImportBatchStatus.partiallyEdited => '部分已改',
    };
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: snapshot.remainingCount == 0
            ? null
            : () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LedgerManagePage(initialImportBatchId: batch.id),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      batch.sourceLabel.isEmpty ? batch.fileName : batch.sourceLabel,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(status, style: const TextStyle(color: AppTheme.secondary)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${DateFormat('yyyy-MM-dd HH:mm').format(batch.createdAt)}  ${batch.fileName}',
                style: const TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                '导入 ${batch.importedCount} 笔，跳过 ${batch.skippedCount} 笔，还剩 ${snapshot.remainingCount} 笔',
                style: const TextStyle(color: AppTheme.secondary),
              ),
              if (snapshot.status != ImportBatchStatus.undone) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => const ImportUndoCoordinator().undo(
                      context: context,
                      ref: ref,
                      snapshot: snapshot,
                    ),
                    child: const Text('撤销本次导入'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
