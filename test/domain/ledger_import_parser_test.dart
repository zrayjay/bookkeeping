import 'dart:convert';

import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_import_parser.dart';
import 'package:bookkeeping/infrastructure/import/gbk_text.dart';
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
        ['日期', '类型', '金额', '分类', '支付方式', '转入方式', '商户', '备注'],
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

  test('still parses legacy template headers named 账户', () {
    final preview = parser.parse(
      fileName: '账单.xlsx',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '账户', '转入账户', '商户', '备注'],
        ['2026-12-01', '支出', '28.00', '餐饮', '微信', '', '瑞幸咖啡', '早餐'],
        ['2026-12-03', '转账', '200', '其他', '微信', '现金', '', '取现'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.readyCount, 2);
    expect(preview.requireValue.rows.last.entry!.counterAccountId, 'cash');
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
    expect(preview.requireValue.rows[1].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[1].message, '已关闭，不计收支，已跳过');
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
    expect(preview.requireValue.rows.first.entry!.categoryId, 'food');
  });

  test('parses Alipay Excel export without order id and maps refunds', () {
    final preview = parser.parse(
      fileName: '支付宝交易明细.xlsx',
      table: const SpreadsheetTable([
        ['导出信息：'],
        ['交易时间', '交易分类', '交易对方', '对方账号', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 11:02:04', '餐饮美食', '淘宝闪购', '/', '黄大叔南宁老友粉外卖订单', '支出', '20.82', '浦发银行储蓄卡(5931)', '交易成功'],
        ['2026-12-20 20:00:00', '退款', '迅充电', '/', '退款-迅充电', '不计收支', '14.51', '浦发银行储蓄卡(5931)', '退款成功'],
        ['2026-12-19 10:00:00', '投资理财', '网商银行', '/', '余额宝-转出到银行卡', '不计收支', '100.00', '中国工商银行储蓄卡(2097)', '交易成功'],
        ['2026-12-19 09:00:00', '投资理财', '网商银行', '/', '支付宝转入到余利宝', '不计收支', '55.00', '账户余额', '交易成功'],
        ['2026-12-18 09:00:00', '投资理财', '网商银行', '/', '银行卡转入到余利宝', '不计收支', '4500.00', '网商银行储蓄卡(2859)', '交易成功'],
        ['2026-12-18 10:00:00', '日用百货', '沃尔玛', '/', '购物', '支出', '13.78', '网商银行储蓄卡(2859)', '交易关闭'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.sourceLabel, '支付宝账单');
    expect(preview.requireValue.readyCount, 4);
    expect(preview.requireValue.skippedCount, 2);
    expect(preview.requireValue.rows[0].entry!.accountId, 'bank');
    expect(preview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(preview.requireValue.rows[0].entry!.note, '黄大叔南宁老友粉外卖订单');
    expect(preview.requireValue.rows[1].entry!.type, TransactionType.refund);
    expect(preview.requireValue.rows[1].entry!.createCategoryName, '退款');
    expect(preview.requireValue.rows[1].message, '将新增分类「退款」');
    expect(preview.requireValue.rows[2].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[2].entry!.accountId, 'alipay');
    expect(preview.requireValue.rows[2].entry!.counterAccountId, 'bank');
    expect(preview.requireValue.rows[2].entry!.createCategoryName, isNull);
    expect(preview.requireValue.rows[2].entry!.categoryId, 'other');
    expect(preview.requireValue.rows[3].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[3].message, '内部转入转出，已跳过');
    expect(preview.requireValue.rows[4].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[4].entry!.accountId, 'bank');
    expect(preview.requireValue.rows[4].entry!.counterAccountId, 'alipay');
    expect(preview.requireValue.rows[4].entry!.createCategoryName, isNull);
    expect(preview.requireValue.rows[4].entry!.categoryId, 'other');
    expect(preview.requireValue.rows[5].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[5].message, '交易关闭，不计收支，已跳过');
  });

  test('parses GBK WeChat and Alipay CSV exports', () {
    const wechat = '''
微信支付账单明细
交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态
2026-12-21 12:30:00,商户消费,瑞幸咖啡,美式,支出,18.00,零钱,支付成功
''';
    const alipay = '''
导出信息：
交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态
2026-12-21 12:30:00,餐饮美食,瑞幸咖啡,美式,支出,18.00,余额,交易成功
''';

    final wechatTable = const SpreadsheetReader().read(
      fileName: '微信支付账单流水文件.csv',
      bytes: GbkText.encode(wechat),
    );
    final wechatPreview = parser.parse(
      fileName: '微信支付账单流水文件.csv',
      table: wechatTable.requireValue,
      accounts: _accounts,
      categories: _categories,
      now: now,
    );
    expect(wechatPreview.requireValue.sourceLabel, '微信支付账单');
    expect(wechatPreview.requireValue.readyCount, 1);
    expect(wechatPreview.requireValue.rows.single.entry!.accountId, 'wechat');
    expect(wechatPreview.requireValue.rows.single.entry!.merchant, '瑞幸咖啡');
    expect(wechatPreview.requireValue.rows.single.entry!.categoryId, 'food');

    final alipayTable = const SpreadsheetReader().read(
      fileName: '支付宝交易明细.csv',
      bytes: GbkText.encode(alipay),
    );
    final alipayPreview = parser.parse(
      fileName: '支付宝交易明细.csv',
      table: alipayTable.requireValue,
      accounts: _accounts,
      categories: _categories,
      now: now,
    );
    expect(alipayPreview.requireValue.sourceLabel, '支付宝账单');
    expect(alipayPreview.requireValue.readyCount, 1);
    expect(alipayPreview.requireValue.rows.single.entry!.accountId, 'alipay');
    expect(alipayPreview.requireValue.rows.single.entry!.categoryId, 'food');
  });

  test('creates missing WeChat categories instead of falling back to 其他', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
        ['2026-12-20 13:00:00', '商户消费', '街角小店', '日用品', '支出', '9.00', '零钱', '支付成功'],
        ['2026-12-20 14:00:00', '微信红包', '张三', '/', '收入', '6.66', '零钱', '已存入零钱'],
        ['2026-12-20 15:00:00', '扫二维码付款', '李四', '收款方备注:二维码收款', '支出', '20.00', '零钱', '已转账'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.readyCount, 4);
    expect(preview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(preview.requireValue.rows[0].entry!.createCategoryName, isNull);
    expect(preview.requireValue.rows[1].message, '将新增分类「商户消费」');
    expect(preview.requireValue.rows[1].entry!.createCategoryName, '商户消费');
    expect(preview.requireValue.rows[2].message, '将新增分类「微信红包」');
    expect(preview.requireValue.rows[2].entry!.createCategoryName, '微信红包');
    expect(preview.requireValue.rows[3].message, '将新增分类「扫二维码付款」');
    expect(preview.requireValue.rows[3].entry!.createCategoryName, '扫二维码付款');
  });

  test('creates missing Alipay categories instead of falling back to 其他', () {
    final preview = parser.parse(
      fileName: '支付宝交易明细.csv',
      table: const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 12:30:00', '餐饮美食', '瑞幸咖啡', '美式', '支出', '18.00', '余额', '交易成功'],
        ['2026-12-21 13:00:00', '保险', '平安保险', '产险保费', '支出', '88.00', '余额', '交易成功'],
        ['2026-12-21 14:00:00', '', '街角小店', '日用品', '支出', '9.00', '余额', '交易成功'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.readyCount, 3);
    expect(preview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(preview.requireValue.rows[0].entry!.createCategoryName, isNull);
    expect(preview.requireValue.rows[1].message, '将新增分类「保险」');
    expect(preview.requireValue.rows[1].entry!.createCategoryName, '保险');
    expect(preview.requireValue.rows[2].message, '将新增分类「街角小店」');
    expect(preview.requireValue.rows[2].entry!.createCategoryName, '街角小店');
  });

  test('keeps blank template categories on 其他 instead of inventing names', () {
    final preview = parser.parse(
      fileName: '账单.xlsx',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
        ['2026-12-21', '支出', '16.00', '', '微信', '便利店'],
        ['2026-12-21', '支出', '18.00', '保险', '微信', '平安保险'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.rows[0].entry!.categoryId, 'other');
    expect(preview.requireValue.rows[0].entry!.createCategoryName, isNull);
    expect(preview.requireValue.rows[1].message, '将新增分类「保险」');
    expect(preview.requireValue.rows[1].entry!.createCategoryName, '保险');
  });

  test('parses WeChat Excel export without order id', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['微信支付账单明细'],
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2025-12-31 20:52:22', '商户消费', '美团平台商户', '薛记炒货', '支出', '12.7', '零钱', '支付成功'],
        ['2025-12-30 12:00:00', '零钱充值', '浦发银行', '/', '/', '100.00', '/', '充值完成'],
        ['2025-12-29 12:00:00', '商户消费', '便利店', '水', '支出', '3.00', '零钱', '已全额退款'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.sourceLabel, '微信支付账单');
    expect(preview.requireValue.readyCount, 3);
    expect(preview.requireValue.skippedCount, 0);
    expect(preview.requireValue.rows[0].entry!.accountId, 'wechat');
    expect(preview.requireValue.rows[0].entry!.amount.fen, 1270);
    expect(preview.requireValue.rows[1].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[1].entry!.accountId, 'bank');
    expect(preview.requireValue.rows[1].entry!.counterAccountId, 'wechat');
    expect(preview.requireValue.rows[2].entry!.type, TransactionType.expense);
  });

  test('warns when official bill declares more records than readable rows', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['微信支付账单明细'],
        ['共993笔记录'],
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2025-12-31 20:52:22', '商户消费', '美团平台商户', '薛记炒货', '支出', '12.7', '零钱', '支付成功'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.readyCount, 1);
    expect(preview.requireValue.notice, contains('993'));
    expect(preview.requireValue.notice, contains('1 笔'));
  });

  test('treats slash order ids as empty and keeps partial refunds', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['微信支付账单明细'],
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态', '交易单号', '商户单号', '备注'],
        ['2025-12-31 20:52:22', '商户消费', '美团平台商户', '薛记炒货', '支出', '12.7', '零钱', '支付成功', '/', '/', '/'],
        ['2025-12-30 12:00:00', '商户消费', '便利店', '水', '支出', '3.00', '零钱', '支付成功', '/', '/', '/'],
        ['2025-11-01 12:00:00', '商户消费', '牛杂煲', '套餐', '支出', '234.00', '零钱', '已退款(¥3.00)', '/', '/', '/'],
        ['2025-11-01 12:10:00', '牛杂煲-退款', '牛杂煲', '退款', '收入', '3.00', '零钱', '已退款¥3.00', '/', '/', '/'],
        ['2025-10-01 12:00:00', '商户消费', '美团', '外卖', '支出', '15.90', '零钱', '已全额退款', '/', '/', '/'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.readyCount, 5);
    expect(preview.requireValue.skippedCount, 0);
    expect(preview.requireValue.rows[0].entry!.fingerprint, isNot(preview.requireValue.rows[1].entry!.fingerprint));
    expect(preview.requireValue.rows[0].entry!.fingerprint, isNot('import-/'));
    expect(preview.requireValue.rows[2].entry!.type, TransactionType.expense);
    expect(preview.requireValue.rows[3].entry!.type, TransactionType.refund);
    expect(preview.requireValue.rows[4].status, ImportRowStatus.ready);
    expect(preview.requireValue.rows[4].entry!.type, TransactionType.expense);
  });

  test('skips closed trades and their matching refunds as not counted', () {
    final preview = parser.parse(
      fileName: '支付宝交易明细.xlsx',
      table: const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-13 17:20:43', '日用百货', '拼多多平台商户', '退款-商品', '不计收支', '13.78', '网商银行储蓄卡(2859)', '退款成功'],
        ['2026-12-09 09:27:33', '日用百货', '拼多多平台商户', '商品', '支出', '13.78', '网商银行储蓄卡(2859)', '交易关闭'],
        ['2026-10-11 21:25:01', '餐饮美食', '饭店', '订单', '不计收支', '59.88', '', '交易关闭'],
        ['2026-11-22 17:25:59', '退款', '面馆', '退款-午饭', '不计收支', '44.00', '账户余额', '退款成功'],
        ['2026-11-22 12:56:34', '餐饮美食', '面馆', '午饭', '支出', '44.00', '账户余额', '交易成功'],
        ['2026-11-08 13:01:13', '退款', '饭店', '退款-订单', '不计收支', '13.99', '账户余额', '退款成功'],
        ['2026-11-10 16:20:02', '餐饮美食', '饭店', '晚饭', '支出', '13.99', '账户余额', '交易成功'],
        ['2026-11-04 09:40:35', '餐饮美食', '饭店', '午饭', '支出', '13.99', '账户余额', '交易关闭'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.rows[0].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[0].message, '对应交易已关闭，不计收支，已跳过');
    expect(preview.requireValue.rows[1].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[1].message, '交易关闭，不计收支，已跳过');
    expect(preview.requireValue.rows[2].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[3].status, ImportRowStatus.ready);
    expect(preview.requireValue.rows[3].entry!.type, TransactionType.refund);
    expect(preview.requireValue.rows[4].status, ImportRowStatus.ready);
    expect(preview.requireValue.rows[4].entry!.type, TransactionType.expense);
    expect(preview.requireValue.rows[5].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[5].message, '对应交易已关闭，不计收支，已跳过');
    expect(preview.requireValue.rows[6].status, ImportRowStatus.ready);
    expect(preview.requireValue.rows[6].entry!.type, TransactionType.expense);
    expect(preview.requireValue.rows[7].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[7].message, '交易关闭，不计收支，已跳过');
  });

  test('imports WeChat full refund pairs instead of skipping both sides', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2025-10-01 12:00:00', '美团平台商户-退款', '美团平台商户', '退款', '收入', '15.90', '零钱', '已全额退款'],
        ['2025-10-01 11:00:00', '商户消费', '美团平台商户', '外卖', '支出', '15.90', '零钱', '已全额退款'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.readyCount, 2);
    expect(preview.requireValue.rows[0].entry!.type, TransactionType.refund);
    expect(preview.requireValue.rows[1].entry!.type, TransactionType.expense);
  });

  test('maps WeChat withdraw and credit card repayment as bank transfers', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 15:00:00', '零钱提现', '浦发银行', '/', '/', '50.00', '零钱', '提现已到账'],
        ['2026-12-20 16:00:00', '信用卡还款', '招商银行信用卡', '/', '支出', '200.00', '零钱', '支付成功'],
        ['2026-12-20 17:00:00', '零钱充值', '浦发银行', '/', '/', '100.00', '浦发银行储蓄卡(5931)', '充值完成'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.readyCount, 3);
    expect(preview.requireValue.rows[0].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[0].entry!.accountId, 'wechat');
    expect(preview.requireValue.rows[0].entry!.counterAccountId, 'bank');
    expect(preview.requireValue.rows[1].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[1].entry!.accountId, 'wechat');
    expect(preview.requireValue.rows[1].entry!.counterAccountId, 'bank');
    expect(preview.requireValue.rows[2].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[2].entry!.accountId, 'bank');
    expect(preview.requireValue.rows[2].entry!.counterAccountId, 'wechat');
  });

  test('maps extra WeChat payment methods and skips wallet credit repayment', () {
    final preview = parser.parse(
      fileName: '微信支付账单流水文件.xlsx',
      table: const SpreadsheetTable([
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:00:00', '商户消费', '便利店', '水', '支出', '3.00', '亲属卡', '支付成功'],
        ['2026-12-20 12:01:00', '商户消费', '便利店', '水', '支出', '3.00', '分付', '支付成功'],
        ['2026-12-20 12:02:00', '商户消费', '便利店', '水', '支出', '3.00', '经营账户', '支付成功'],
        ['2026-12-20 12:03:00', '分付还款', '分付', '/', '支出', '30.00', '零钱', '支付成功'],
        ['2026-12-20 12:04:00', '转入零钱通-来自零钱', '零钱通', '/', '/', '100.00', '零钱', '支付成功'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.readyCount, 3);
    expect(preview.requireValue.rows[0].entry!.accountId, 'wechat');
    expect(preview.requireValue.rows[1].entry!.accountId, 'wechat');
    expect(preview.requireValue.rows[2].entry!.accountId, 'wechat');
    expect(preview.requireValue.rows[3].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[3].message, '信用还款，已跳过');
    expect(preview.requireValue.rows[4].status, ImportRowStatus.skipped);
  });

  test('maps Huabei repayment without double counting spends', () {
    final preview = parser.parse(
      fileName: '支付宝交易明细.xlsx',
      table: const SpreadsheetTable([
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-20 12:00:00', '餐饮美食', '面馆', '午饭', '支出', '18.00', '花呗', '交易成功'],
        ['2026-12-20 13:00:00', '信用借还', '花呗', '花呗主动还款', '不计收支', '200.00', '账户余额', '交易成功'],
        ['2026-12-20 14:00:00', '信用借还', '花呗', '花呗主动还款', '不计收支', '200.00', '浦发银行储蓄卡(5931)', '交易成功'],
        ['2026-12-20 15:00:00', '信用借还', '花呗', '花呗还款', '支出', '80.00', '账户余额', '交易成功'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: DateTime(2026, 12, 24, 10),
    );

    expect(preview.requireValue.rows[0].entry!.type, TransactionType.expense);
    expect(preview.requireValue.rows[0].entry!.accountId, 'alipay');
    expect(preview.requireValue.rows[1].status, ImportRowStatus.skipped);
    expect(preview.requireValue.rows[2].entry!.type, TransactionType.transfer);
    expect(preview.requireValue.rows[2].entry!.accountId, 'bank');
    expect(preview.requireValue.rows[2].entry!.counterAccountId, 'alipay');
    expect(preview.requireValue.rows[3].status, ImportRowStatus.skipped);
  });

  test('keeps two identical same-day rows as separate imports', () {
    final preview = parser.parse(
      fileName: 'same.csv',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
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
        ['日期', '类型', '金额', '支付方式'],
        ['2026-12-24', '支出', '10', '微信'],
        ['2026-12-20', '支出', '10', '火星账户'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.errorCount, 2);
    expect(preview.requireValue.rows.first.message, '日期不能超过今天');
    expect(preview.requireValue.rows.last.message, '支付方式无法识别');
  });

  test('reads generated xlsx template and csv text', () {
    final bytes = const ImportTemplateWriter().buildXlsx();
    final xlsx = const SpreadsheetReader().read(fileName: '记账导入模板.xlsx', bytes: bytes);
    expect(xlsx.isSuccess, isTrue);
    expect(xlsx.requireValue.rows.first, contains('支付方式'));
    expect(xlsx.requireValue.rows.first, contains('转入方式'));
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
      bytes: utf8.encode('日期,类型,金额,分类,支付方式,商户\n2026-12-01,支出,12.50,餐饮,现金,食堂\n'),
    );
    expect(csv.requireValue.rows.length, 2);
  });

  test('rejects category names longer than 8 characters', () {
    final preview = parser.parse(
      fileName: 'a.csv',
      table: const SpreadsheetTable([
        ['日期', '类型', '金额', '分类', '支付方式', '商户'],
        ['2026-12-21', '支出', '16.00', '一二三四五六七八九', '微信', '面馆'],
      ]),
      accounts: _accounts,
      categories: _categories,
      now: now,
    );

    expect(preview.requireValue.readyCount, 0);
    expect(preview.requireValue.rows.single.status, ImportRowStatus.error);
    expect(preview.requireValue.rows.single.message, '分类名称最多 8 个字');
  });
}
