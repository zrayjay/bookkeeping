import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/capture/entities/capture_input.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import 'capture_commands.dart';

class CaptureBatchSummary {
  const CaptureBatchSummary({
    required this.processed,
    required this.posted,
    required this.drafted,
    required this.duplicates,
    required this.failed,
    required this.skipped,
    this.singlePosted,
    this.singleDraft,
    this.singleFailure,
    this.camera = false,
  });

  static const maxBatchSize = 9;

  final int processed;
  final int posted;
  final int drafted;
  final int duplicates;
  final int failed;
  final int skipped;
  final LedgerTransaction? singlePosted;
  final CaptureDraft? singleDraft;
  final String? singleFailure;
  final bool camera;

  String get _noun => camera ? '照片' : '截图';

  bool get hasDrafts => drafted > 0;

  String get message {
    if (processed == 1 && skipped == 0) {
      if (singlePosted != null) {
        return '已记 ${singlePosted!.amount.formatYuan()} · ${singlePosted!.merchant}';
      }
      if (singleDraft != null) {
        return '已放入待确认：${singleDraft!.reason}';
      }
      if (singleFailure != null) {
        return singleFailure!;
      }
      if (failed == 1) {
        return '$_noun读取失败';
      }
    }
    final parts = <String>[
      if (posted > 0) '入账 $posted 笔',
      if (drafted > 0) '待确认 $drafted 笔',
      if (duplicates > 0) '重复 $duplicates 张',
      if (failed > 0) '失败 $failed 张',
    ];
    final head = processed == 0 ? '没有识别到可用$_noun' : '已处理 $processed 张';
    final body = parts.isEmpty ? head : '$head：${parts.join('，')}';
    if (skipped > 0) {
      return '$body。一次最多识别 $maxBatchSize 张，已跳过其余 $skipped 张';
    }
    return body;
  }
}

class IngestCaptureBatch {
  IngestCaptureBatch(this._ingest);

  final IngestCapture _ingest;

  Future<CaptureBatchSummary> call(
    List<CaptureInput> inputs, {
    int unreadable = 0,
    int skipped = 0,
    void Function(int current, int total)? onProgress,
    bool camera = false,
  }) async {
    final safeUnreadable = unreadable < 0 ? 0 : unreadable;
    final safeSkipped = skipped < 0 ? 0 : skipped;
    final selected = inputs.take(CaptureBatchSummary.maxBatchSize).toList();
    final remaining = CaptureBatchSummary.maxBatchSize - selected.length;
    final countedUnreadable = safeUnreadable < remaining ? safeUnreadable : remaining;
    final totalSkipped = safeSkipped + (inputs.length - selected.length) + (safeUnreadable - countedUnreadable);
    final total = selected.length + countedUnreadable;
    var posted = 0;
    var drafted = 0;
    var duplicates = 0;
    var failed = countedUnreadable;
    LedgerTransaction? singlePosted;
    CaptureDraft? singleDraft;
    String? singleFailure;

    await AppLog.info(
      'capture',
      camera ? '开始识别照片' : '开始批量识别截图',
      detail: 'count=${selected.length} skipped=$totalSkipped unreadable=$countedUnreadable',
    );

    for (var i = 0; i < selected.length; i++) {
      onProgress?.call(i + 1, total == 0 ? selected.length : total);
      try {
        final result = await _ingest.call(selected[i]);
        result.fold(
          (value) {
            if (value.transaction != null) {
              posted += 1;
              singlePosted = value.transaction;
            } else if (value.draft != null) {
              drafted += 1;
              singleDraft = value.draft;
            }
          },
          (failure) {
            if (failure.code == FailureCode.duplicateSuspected) {
              duplicates += 1;
              singleFailure = failure.message;
            } else {
              failed += 1;
              singleFailure = failure.message;
            }
          },
        );
      } catch (error, stack) {
        failed += 1;
        singleFailure = '${camera ? '拍照' : '截图'}识别失败：$error';
        await AppLog.error('capture', '批量识别中断一张${camera ? '照片' : '截图'}', error: error, stackTrace: stack);
      }
    }
    if (countedUnreadable > 0) {
      onProgress?.call(total, total);
    }

    final summary = CaptureBatchSummary(
      processed: total,
      posted: posted,
      drafted: drafted,
      duplicates: duplicates,
      failed: failed,
      skipped: totalSkipped,
      singlePosted: total == 1 ? singlePosted : null,
      singleDraft: total == 1 ? singleDraft : null,
      singleFailure: total == 1 ? singleFailure : null,
      camera: camera,
    );
    await AppLog.info('capture', summary.message);
    return summary;
  }
}
