import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../domain/ledger/import/ledger_import_models.dart';
import '../../domain/ledger/import/ledger_import_schema.dart';
import 'gbk_text.dart';
import 'xlsx_style_repair.dart';

class SpreadsheetReader {
  const SpreadsheetReader();

  Result<SpreadsheetTable> read({
    required String fileName,
    required List<int> bytes,
  }) {
    if (bytes.isEmpty) {
      return const Failure(AppFailure(FailureCode.importFailed, '文件是空的'));
    }
    if (bytes.length > ImportLimits.maxFileBytes) {
      return const Failure(AppFailure(FailureCode.importFailed, '文件超过 5 MB，请拆分后再导入'));
    }

    final lower = fileName.toLowerCase();
    try {
      if (lower.endsWith('.csv') || lower.endsWith('.txt')) {
        return Success(SpreadsheetTable(_readCsv(bytes)));
      }
      if (lower.endsWith('.xlsx')) {
        return Success(SpreadsheetTable(_readXlsx(bytes)));
      }
      if (lower.endsWith('.xls')) {
        return const Failure(AppFailure(FailureCode.importFailed, '暂不支持旧版 .xls，请另存为 .xlsx 或 .csv'));
      }
      if (_looksLikeXlsx(bytes)) {
        return Success(SpreadsheetTable(_readXlsx(bytes)));
      }
      return Success(SpreadsheetTable(_readCsv(bytes)));
    } on AppFailure catch (failure) {
      return Failure(failure);
    } catch (_) {
      return const Failure(AppFailure(FailureCode.importFailed, '无法读取这个表格，请确认是 Excel 或 CSV'));
    }
  }

  List<List<String>> _readXlsx(List<int> bytes) {
    Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } catch (_) {
      excel = Excel.decodeBytes(repairXlsxStyles(bytes));
    }
    if (excel.tables.isEmpty) {
      throw const AppFailure(FailureCode.importFailed, 'Excel 里没有工作表');
    }
    final sheet = excel.tables[LedgerImportSchema.sheetName] ??
        excel.tables.values.firstWhere(
          (item) => item.sheetName != LedgerImportSchema.guideSheetName,
          orElse: () => excel.tables.values.first,
        );
    return sheet.rows.map((row) => row.map(_cellText).toList()).toList();
  }

  List<List<String>> _readCsv(List<int> bytes) {
    final text = _decodeText(bytes);
    final delimiter = text.contains('\t') && !text.contains(',') ? '\t' : ',';
    final rows = CsvToListConverter(
      fieldDelimiter: delimiter,
      shouldParseNumbers: false,
      eol: '\n',
    ).convert(text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
    return rows.map((row) => row.map((cell) => '$cell'.trim()).toList()).toList();
  }

  String _decodeText(List<int> bytes) {
    var data = bytes;
    if (data.length >= 3 && data[0] == 0xEF && data[1] == 0xBB && data[2] == 0xBF) {
      data = data.sublist(3);
    }
    try {
      return utf8.decode(data);
    } on FormatException {
      try {
        return GbkText.decode(data);
      } catch (_) {
        return GbkText.decode(data);
      }
    }
  }

  bool _looksLikeXlsx(List<int> bytes) {
    return bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  }

  String _cellText(Data? cell) {
    final value = cell?.value;
    if (value == null) return '';
    if (value is DateCellValue) {
      return '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    }
    if (value is DateTimeCellValue) {
      final date =
          '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
      final time =
          '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}:${value.second.toString().padLeft(2, '0')}';
      return '$date $time';
    }
    if (value is DoubleCellValue) {
      final number = value.value;
      if (number == number.roundToDouble()) {
        return number.toInt().toString();
      }
      return number.toString();
    }
    return value.toString().trim();
  }
}
