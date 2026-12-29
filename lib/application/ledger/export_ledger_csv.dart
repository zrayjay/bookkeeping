import 'dart:convert';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/ledger_csv_exporter.dart';

class ExportLedgerCsv {
  ExportLedgerCsv(this._repository, {LedgerCsvExporter? exporter})
      : _exporter = exporter ?? const LedgerCsvExporter();

  final LedgerRepository _repository;
  final LedgerCsvExporter _exporter;

  Future<Result<List<int>>> call() async {
    try {
      await _repository.ensureSeeded();
      final csv = _exporter.export(
        transactions: await _repository.listTransactions(),
        accounts: await _repository.listAccounts(),
        categories: await _repository.listCategories(),
      );
      await AppLog.info('ledger', '已导出流水 CSV');
      return Success(utf8.encode('\uFEFF$csv'));
    } catch (error, stack) {
      await AppLog.error('ledger', '导出流水失败', error: error, stackTrace: stack);
      return const Failure(AppFailure(FailureCode.storageFailed, '导出流水失败'));
    }
  }

  String fileName(DateTime now) {
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return '记账流水-$stamp.csv';
  }
}
