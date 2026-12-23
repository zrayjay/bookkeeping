import 'package:excel/excel.dart';

import '../../domain/ledger/import/ledger_import_schema.dart';

class ImportTemplateWriter {
  const ImportTemplateWriter();

  List<int> buildXlsx() {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, LedgerImportSchema.sheetName);
    final billSheet = excel[LedgerImportSchema.sheetName];
    _writeRow(billSheet, 0, LedgerImportSchema.headers);
    for (var i = 0; i < LedgerImportSchema.sampleRows.length; i++) {
      _writeRow(billSheet, i + 1, LedgerImportSchema.sampleRows[i]);
    }

    final guide = excel[LedgerImportSchema.guideSheetName];
    guide.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0), TextCellValue('填写说明'));
    for (var i = 0; i < LedgerImportSchema.guideLines.length; i++) {
      guide.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: i + 2),
        TextCellValue(LedgerImportSchema.guideLines[i]),
      );
    }

    final bytes = excel.encode();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('无法生成导入模板');
    }
    return bytes;
  }

  void _writeRow(Sheet sheet, int rowIndex, List<String> values) {
    for (var i = 0; i < values.length; i++) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: i, rowIndex: rowIndex),
        TextCellValue(values[i]),
      );
    }
  }
}
