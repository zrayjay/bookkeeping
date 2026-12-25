import 'dart:io';

import 'package:bookkeeping/infrastructure/import/import_template_writer.dart';
import 'package:bookkeeping/infrastructure/import/spreadsheet_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads generated template xlsx', () {
    final table = const SpreadsheetReader().read(
      fileName: '记账导入模板.xlsx',
      bytes: const ImportTemplateWriter().buildXlsx(),
    );
    expect(table.isSuccess, isTrue);
    expect(table.requireValue.rows.first, contains('日期'));
  });

  test('reads official Alipay and WeChat Excel exports when present', () {
    const alipay = r'D:\Dowloads\Chrome\支付宝交易明细(20260923-20261223).xlsx';
    const wechat = r'D:\Dowloads\Chrome\微信支付账单流水文件(20250101-20251231)_20261223093257.xlsx';
    if (!File(alipay).existsSync() || !File(wechat).existsSync()) {
      return;
    }

    final alipayTable = const SpreadsheetReader().read(
      fileName: '支付宝交易明细.xlsx',
      bytes: File(alipay).readAsBytesSync(),
    );
    expect(alipayTable.isSuccess, isTrue);
    expect(
      alipayTable.requireValue.rows.any((row) => row.contains('交易时间') && row.contains('收/支')),
      isTrue,
    );
    final alipayHeader = alipayTable.requireValue.rows.indexWhere((row) => row.contains('交易时间'));
    expect(alipayTable.requireValue.rows[alipayHeader + 1].first, contains('-'));

    final wechatTable = const SpreadsheetReader().read(
      fileName: '微信支付账单流水文件.xlsx',
      bytes: File(wechat).readAsBytesSync(),
    );
    expect(wechatTable.isSuccess, isTrue);
    expect(
      wechatTable.requireValue.rows.any((row) => row.contains('交易时间') && row.contains('金额(元)')),
      isTrue,
    );
  });
}
