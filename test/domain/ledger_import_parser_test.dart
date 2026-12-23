import 'dart:convert';

import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_import_parser.dart';
import 'package:bookkeeping/infrastructure/import/import_template_writer.dart';
import 'package:bookkeeping/infrastructure/import/spreadsheet_reader.dart';
import 'package:flutter_test/flutter_test.dart';

const _accounts = [
  Account(id: 'wechat', name: '微信', sortOrder: 1),
  Account(id: 'alipay', name: '支付宝', sortOrder: 2),
  Account(id: 'cash', name: '现金', sortOrder: 3),
  Account(id: 'bank', name: '银行卡', sortOrder: 4),
];

const _categories = [
  Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
  Category(id: 'other', name: '其他', type: TransactionType.expense, sortOrder: 2),
  Category(id: 'salary', name: '工资', type: TransactionType.income, sortOrder: 3),
  Category(id: 'income_other', name: '其他收入', type: TransactionType.income, sortOrder: 4),
];

void main() {
  const parser = LedgerImportParser();
  final now = DateTime(2026, 12, 23, 10);

  test('parses the official template columns', () {
    final preview = parser.parse(
      fileName: '账单.xlsx',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '账户', '转入账户', '商户', '备注'],
        ['2026-12-01', '支出', '28.00', '餐饮', '微信', '', '瑞幸咖啡', '早餐'],
        ['2026-12-02', '收入', '8000', '工资', '银行卡', '', '公司', ''],
        ['2026-12-03', '转账', '200', '其他', '微信', '现金', '', '取现'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.isSuccess, isTrue);
    expect(preview.requireValue.readyCount, 3);
    expect(preview.requireValue.rows.first.entry!.merchant, '瑞幸咖啡');
    expect(preview.requireValue.rows[2].entry!.counterAccountId, 'cash');
  });

  test('parses WeChat export headers and skips closed trades', () {
    final preview = parser.parse(
      fileName: '微信支付账单.csv',
      table: const SpreadsheetTable([
        ['微信支付账单明细'],
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态', '交易单号', '商户单号', '备注'],
        ['2026-12-20 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功', 'wx-1', 'm-1', ''],
        ['2026-12-20 13:00:00', '商户消费', '便利店', '水', '支出', '3.00', '零钱', '已关闭', 'wx-2', 'm-2', ''],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.sourceLabel, '微信支付账单');
    expect(preview.requireValue.readyCount, 1);
    expect(preview.requireValue.skippedCount, 1);
    expect(preview.requireValue.rows.first.entry!.accountId, 'wechat');
    expect(preview.requireValue.rows.first.entry!.fingerprint, 'import-wx-1');
  });

  test('parses official Alipay bills using 收/支 instead of 类型', () {
    final preview = parser.parse(
      fileName: 'alipay.csv',
      table: const SpreadsheetTable([
        ['支付宝交易记录明细查询'],
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态', '交易订单号', '商家订单号', '备注'],
        ['2026-12-20 12:30:00', '餐饮美食', '瑞幸咖啡', '美式', '支出', '18.00', '余额', '交易成功', 'ali-1', 'm-1', ''],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.sourceLabel, '支付宝账单');
    expect(preview.requireValue.readyCount, 1);
    expect(preview.requireValue.rows.first.entry!.accountId, 'alipay');
    expect(preview.requireValue.rows.first.entry!.type, TransactionType.expense);
  });

  test('keeps two identical same-day rows as separate imports', () {
    final preview = parser.parse(
      fileName: 'same.csv',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '账户', '商户'],
        ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
        ['2026-12-21', '支出', '16.00', '餐饮', '微信', '面馆'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.readyCount, 2);
  });

  test('rejects future dates and unknown accounts', () {
    final preview = parser.parse(
      fileName: 'bad.csv',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '账户'],
        ['2026-12-24', '支出', '10', '微信'],
        ['2026-12-20', '支出', '10', '火星账户'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.errorCount, 2);
    expect(preview.requireValue.rows.first.message, '日期不能超过今天');
    expect(preview.requireValue.rows.last.message, '账户无法识别');
  });

  test('reads generated xlsx template and csv text', () {
    final bytes = const ImportTemplateWriter().buildXlsx();
    final xlsx = const SpreadsheetReader().read(fileName: '记账导入模板.xlsx', bytes: bytes);
    expect(xlsx.isSuccess, isTrue);
    final preview = parser.parse(
      fileName: '记账导入模板.xlsx',
      table: xlsx.requireValue,
      accounts: _accounts,
      categories: _categories,
      now: now,
    );
    expect(preview.requireValue.readyCount, 3);

    final csv = const SpreadsheetReader().read(
      fileName: 'bill.csv',
      bytes: utf8.encode('日期,类型,金额,分类,账户,商户\n2026-12-01,支出,12.50,餐饮,现金,食堂\n'),
    );
    expect(csv.requireValue.rows.length, 2);
  });
}
