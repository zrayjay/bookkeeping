import 'dart:io';

import 'package:bookkeeping/infrastructure/import/gbk_text.dart';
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

  test('reads GBK WeChat and Alipay CSV exports', () {
    const wechat = '''
微信支付账单明细
共1笔记录
交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态
2026-12-21 12:30:00,商户消费,瑞幸咖啡,美式,支出,18.00,零钱,支付成功
''';
    const alipay = '''
导出信息：
共1笔记录
交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态
2026-12-21 12:30:00,餐饮美食,瑞幸咖啡,美式,支出,18.00,余额,交易成功
''';

    final wechatTable = const SpreadsheetReader().read(
      fileName: '微信支付账单流水文件.csv',
      bytes: GbkText.encode(wechat),
    );
    expect(wechatTable.isSuccess, isTrue);
    expect(
      wechatTable.requireValue.rows.any((row) => row.contains('交易时间') && row.contains('金额(元)')),
      isTrue,
    );

    final alipayTable = const SpreadsheetReader().read(
      fileName: '支付宝交易明细.csv',
      bytes: GbkText.encode(alipay),
    );
    expect(alipayTable.isSuccess, isTrue);
    expect(
      alipayTable.requireValue.rows.any((row) => row.contains('交易时间') && row.contains('金额')),
      isTrue,
    );
  });

  test('reads the downloaded Alipay CSV when present', () {
    const path = '/Users/rayjay/Downloads/支付宝交易明细(20260101-20261225).csv';
    if (!File(path).existsSync()) return;
    final table = const SpreadsheetReader().read(
      fileName: '支付宝交易明细.csv',
      bytes: File(path).readAsBytesSync(),
    );
    expect(table.isSuccess, isTrue);
    expect(
      table.requireValue.rows.any((row) => row.contains('交易时间') && row.contains('金额')),
      isTrue,
    );
  });

  test('reads official Alipay and WeChat Excel exports when present', () {
    const candidates = [
      (
        r'D:\Dowloads\Chrome\支付宝交易明细(20260923-20261223).xlsx',
        r'D:\Dowloads\Chrome\微信支付账单流水文件(20250101-20251231)_20261223093257.xlsx',
      ),
      (
        '/Users/rayjay/Downloads/支付宝交易明细(20260923-20261223).xlsx',
        '/Users/rayjay/Downloads/微信支付账单流水文件(20250101-20251231)_20261223093257.xlsx',
      ),
    ];
    final found = candidates.where((pair) => File(pair.$1).existsSync() && File(pair.$2).existsSync());
    if (found.isEmpty) return;
    final alipay = found.first.$1;
    final wechat = found.first.$2;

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
