import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/domain/ledger/services/ledger_import_parser.dart';
import 'package:bookkeeping/infrastructure/import/gbk_text.dart';
import 'package:bookkeeping/infrastructure/import/spreadsheet_reader.dart';
import 'package:flutter_test/flutter_test.dart';

const _accounts = [
  Account(id: 'wechat', name: '微信', sortOrder: 1),
  Account(id: 'alipay', name: '支付宝', sortOrder: 2),
  Account(id: 'cash', name: '现金', sortOrder: 3),
  Account(id: 'bank', name: '银行卡', sortOrder: 4),
];

const _seedCategories = [
  Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
  Category(id: 'transport', name: '交通', type: TransactionType.expense, sortOrder: 2),
  Category(id: 'daily', name: '日用', type: TransactionType.expense, sortOrder: 3),
  Category(id: 'shopping', name: '购物', type: TransactionType.expense, sortOrder: 4),
  Category(id: 'housing', name: '居住', type: TransactionType.expense, sortOrder: 5),
  Category(id: 'medical', name: '医疗', type: TransactionType.expense, sortOrder: 6),
  Category(id: 'fun', name: '娱乐', type: TransactionType.expense, sortOrder: 7),
  Category(id: 'other', name: '其他', type: TransactionType.expense, sortOrder: 8),
  Category(id: 'salary', name: '工资', type: TransactionType.income, sortOrder: 9),
  Category(id: 'income_other', name: '其他收入', type: TransactionType.income, sortOrder: 10),
];

void main() {
  const parser = LedgerImportParser();
  final now = DateTime(2026, 12, 24, 10);

  ImportPreview parse(
    List<List<String>> rows, {
    String fileName = '账单.csv',
    List<Category> categories = _seedCategories,
  }) {
    return parser
        .parse(
          fileName: fileName,
          table: SpreadsheetTable(rows),
          accounts: _accounts,
          categories: categories,
          now: now,
        )
        .requireValue;
  }

  ParsedImportEntry entryOf(ImportPreview preview, int index) => preview.rows[index].entry!;

  test('template blank categories stay on 其他 and filled unknown names are created', () {
    final preview = parse([
      ['日期', '类型', '金额', '分类', '支付方式', '商户'],
      ['2026-12-21', '支出', '16.00', '', '微信', '便利店'],
      ['2026-12-21', '收入', '20.00', '', '现金', '红包'],
      ['2026-12-21', '支出', '18.00', '其他', '微信', '杂项'],
      ['2026-12-21', '支出', '88.00', '保险', '微信', '平安保险'],
      ['2026-12-21', '收入', '55.00', '转账红包', '支付宝', '小蚕'],
      ['2026-12-21', '支出', '9.00', '一二三四五六七八九', '微信', '超长分类'],
    ]);

    expect(preview.rows[0].entry!.categoryId, 'other');
    expect(preview.rows[0].entry!.createCategoryName, isNull);
    expect(preview.rows[1].entry!.categoryId, 'income_other');
    expect(preview.rows[1].entry!.createCategoryName, isNull);
    expect(preview.rows[2].entry!.categoryId, 'other');
    expect(preview.rows[2].entry!.createCategoryName, isNull);
    expect(preview.rows[3].message, '将新增分类「保险」');
    expect(preview.rows[3].entry!.createCategoryName, '保险');
    expect(preview.rows[4].message, '将新增分类「转账红包」');
    expect(preview.rows[4].entry!.createCategoryName, '转账红包');
    expect(preview.rows[5].status, ImportRowStatus.error);
    expect(preview.rows[5].message, '分类名称最多 8 个字');
  });

  test('Alipay named, blank, 其他 and refund categories follow create-or-keep rules', () {
    final preview = parse(
      [
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 12:30:00', '餐饮美食', '瑞幸咖啡', '美式', '支出', '18.00', '余额', '交易成功'],
        ['2026-12-21 13:00:00', '保险', '平安保险', '产险保费', '支出', '88.00', '余额', '交易成功'],
        ['2026-12-21 14:00:00', '', '街角小店', '收款', '支出', '9.00', '余额', '交易成功'],
        ['2026-12-21 15:00:00', '其他', '杂货铺', '日用品', '支出', '6.00', '余额', '交易成功'],
        ['2026-12-21 16:00:00', '收入', '闲鱼', '旧手机', '收入', '200.00', '余额', '交易成功'],
        ['2026-12-21 17:00:00', '退款', '迅充电', '退款-迅充电', '不计收支', '14.51', '余额', '退款成功'],
        ['2026-12-21 18:00:00', '/', '路口摊', '烤肠', '支出', '5.00', '余额', '交易成功'],
        ['2026-12-21 19:00:00', '一二三四五六七八九', '超长店', '商品', '支出', '3.00', '余额', '交易成功'],
      ],
      fileName: '支付宝交易明细.csv',
    );

    expect(preview.sourceLabel, '支付宝账单');
    expect(entryOf(preview, 0).categoryId, 'food');
    expect(entryOf(preview, 0).createCategoryName, isNull);
    expect(preview.rows[1].message, '将新增分类「保险」');
    expect(entryOf(preview, 1).createCategoryName, '保险');
    expect(preview.rows[2].message, '将新增分类「街角小店」');
    expect(entryOf(preview, 2).createCategoryName, '街角小店');
    expect(entryOf(preview, 3).categoryId, 'other');
    expect(entryOf(preview, 3).createCategoryName, isNull);
    expect(entryOf(preview, 4).categoryId, 'income_other');
    expect(entryOf(preview, 4).createCategoryName, isNull);
    expect(entryOf(preview, 5).type, TransactionType.refund);
    expect(preview.rows[5].message, '将新增分类「退款」');
    expect(entryOf(preview, 5).createCategoryName, '退款');
    expect(preview.rows[6].message, '将新增分类「路口摊」');
    expect(entryOf(preview, 6).createCategoryName, '路口摊');
    expect(preview.rows[7].status, ImportRowStatus.error);
    expect(preview.rows[7].message, '分类名称最多 8 个字');
  });

  test('Alipay refunds keep the original official category when the bill names one', () {
    final preview = parse(
      [
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 17:00:00', '交通出行', '铁路12306', '退款-火车票', '不计收支', '156.93', '余额', '退款成功'],
        ['2026-12-21 18:00:00', '退款', '迅充电', '退款-迅充电', '不计收支', '14.51', '余额', '退款成功'],
      ],
      fileName: '支付宝交易明细.csv',
    );

    expect(entryOf(preview, 0).type, TransactionType.refund);
    expect(entryOf(preview, 0).categoryId, 'transport');
    expect(entryOf(preview, 0).createCategoryName, isNull);
    expect(entryOf(preview, 1).type, TransactionType.refund);
    expect(preview.rows[1].message, '将新增分类「退款」');
    expect(entryOf(preview, 1).createCategoryName, '退款');
  });

  test('WeChat rows without a category column match existing categories or create missing ones', () {
    final preview = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
        ['2026-12-20 12:40:00', '商户消费', '美团平台商户', '外卖', '支出', '15.90', '零钱', '支付成功'],
        ['2026-12-20 12:50:00', '商户消费', '便利店', '水', '支出', '3.00', '零钱', '支付成功'],
        ['2026-12-20 13:00:00', '商户消费', '滴滴出行', '快车', '支出', '22.00', '零钱', '支付成功'],
        ['2026-12-20 13:10:00', '商户消费', '街角小店', '收款', '支出', '9.00', '零钱', '支付成功'],
        ['2026-12-20 14:00:00', '微信红包', '张三', '/', '收入', '6.66', '零钱', '已存入零钱'],
        ['2026-12-20 15:00:00', '扫二维码付款', '李四', '收款方备注:二维码收款', '支出', '20.00', '零钱', '已转账'],
        ['2026-12-20 16:00:00', '其他', '王五', '/', '收入', '8.00', '零钱', '已存入零钱'],
        ['2026-12-20 17:00:00', '其他', '打开拼多多，领更多现金红包', '/', '收入', '1.20', '零钱', '已存入零钱'],
        ['2026-12-20 18:00:00', '商户消费', '便利店', '水', '支出', '3.00', '零钱', '已关闭'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
    );

    expect(preview.sourceLabel, '微信支付账单');
    expect(entryOf(preview, 0).categoryId, 'food');
    expect(entryOf(preview, 1).categoryId, 'food');
    expect(entryOf(preview, 2).categoryId, 'daily');
    expect(entryOf(preview, 3).categoryId, 'transport');
    expect(preview.rows[4].message, '将新增分类「商户消费」');
    expect(entryOf(preview, 4).createCategoryName, '商户消费');
    expect(preview.rows[5].message, '将新增分类「微信红包」');
    expect(entryOf(preview, 5).createCategoryName, '微信红包');
    expect(preview.rows[6].message, '将新增分类「扫二维码付款」');
    expect(entryOf(preview, 6).createCategoryName, '扫二维码付款');
    expect(preview.rows[7].message, '将新增分类「王五」');
    expect(entryOf(preview, 7).createCategoryName, '王五');
    expect(entryOf(preview, 8).categoryId, 'income_other');
    expect(entryOf(preview, 8).createCategoryName, isNull);
    expect(preview.rows[9].status, ImportRowStatus.skipped);
  });

  test('WeChat refunds create 退款 instead of matching merchant keywords', () {
    final preview = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:00:00', '美团平台商户-退款', '美团平台商户', '退款', '收入', '15.90', '零钱', '已全额退款'],
        ['2026-12-20 13:00:00', '迅充电-退款', '迅充电', '退款', '收入', '14.51', '零钱', '已全额退款'],
        ['2026-12-20 14:00:00', '商户消费', '牛杂煲', '套餐', '支出', '3.00', '零钱', '已退款(¥3.00)'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
    );

    expect(entryOf(preview, 0).type, TransactionType.refund);
    expect(preview.rows[0].message, '将新增分类「退款」');
    expect(entryOf(preview, 0).createCategoryName, '退款');
    expect(entryOf(preview, 0).categoryId, isNot('food'));
    expect(entryOf(preview, 1).type, TransactionType.refund);
    expect(preview.rows[1].message, '将新增分类「退款」');
    expect(entryOf(preview, 1).createCategoryName, '退款');
    expect(entryOf(preview, 1).categoryId, isNot('transport'));
    expect(entryOf(preview, 2).type, TransactionType.expense);
  });

  test('WeChat transfers keep 其他 and do not invent categories from trade type', () {
    final preview = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 15:00:00', '零钱提现', '浦发银行', '/', '/', '50.00', '零钱', '提现已到账'],
        ['2026-12-20 16:00:00', '信用卡还款', '招商银行信用卡', '/', '支出', '200.00', '零钱', '支付成功'],
        ['2026-12-20 17:00:00', '零钱充值', '浦发银行', '/', '/', '100.00', '浦发银行储蓄卡(5931)', '充值完成'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
    );

    expect(preview.readyCount, 3);
    for (final row in preview.rows) {
      expect(row.entry!.type, TransactionType.transfer);
      expect(row.entry!.categoryId, 'other');
      expect(row.entry!.createCategoryName, isNull);
      expect(row.message, isNot(contains('将新增分类')));
    }
  });

  test('existing short category names in notes do not steal WeChat trade types', () {
    final preview = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 15:00:00', '扫二维码付款', '李四', '收款方备注:二维码收款', '支出', '20.00', '零钱', '已转账'],
        ['2026-12-20 16:00:00', '商户消费', '宠物店', '猫粮', '支出', '30.00', '零钱', '支付成功'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
      categories: [
        ..._seedCategories,
        const Category(id: 'custom_recv', name: '收款', type: TransactionType.expense, sortOrder: 11),
        const Category(id: 'custom_pet', name: '宠物', type: TransactionType.expense, sortOrder: 12),
      ],
    );

    expect(preview.rows[0].message, '将新增分类「扫二维码付款」');
    expect(entryOf(preview, 0).createCategoryName, '扫二维码付款');
    expect(entryOf(preview, 0).categoryId, isNot('custom_recv'));
    expect(entryOf(preview, 1).categoryId, 'custom_pet');
    expect(entryOf(preview, 1).createCategoryName, isNull);
  });

  test('renamed or deleted built-in categories still resolve WeChat merchant keywords', () {
    final renamed = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
      categories: [
        const Category(id: 'food', name: '吃饭', type: TransactionType.expense, sortOrder: 1),
        ..._seedCategories.skip(1),
      ],
    );
    expect(entryOf(renamed, 0).categoryId, 'food');
    expect(entryOf(renamed, 0).createCategoryName, isNull);

    final deleted = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:30:00', '商户消费', '瑞幸咖啡', '美式', '支出', '18.00', '零钱', '支付成功'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
      categories: _seedCategories.where((item) => item.id != 'food').toList(),
    );
    expect(deleted.rows[0].message, '将新增分类「商户消费」');
    expect(entryOf(deleted, 0).createCategoryName, '商户消费');
  });

  test('WeChat trade types longer than 8 characters fall back to a short merchant name', () {
    final preview = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:30:00', '微信红包（单发）', '发给姑姑', '/', '支出', '200.00', '零钱', '支付成功'],
        ['2026-12-20 13:00:00', '某某平台商户超长类型', '路口摊', '烤肠', '支出', '5.00', '零钱', '支付成功'],
        ['2026-12-20 14:00:00', '某某平台商户超长类型', '非常非常长的商户名称', '商品', '支出', '6.00', '零钱', '支付成功'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
    );

    expect(preview.rows[0].message, '将新增分类「微信红包（单发）」');
    expect(entryOf(preview, 0).createCategoryName, '微信红包（单发）');
    expect(preview.rows[1].message, '将新增分类「路口摊」');
    expect(entryOf(preview, 1).createCategoryName, '路口摊');
    expect(entryOf(preview, 2).categoryId, 'other');
    expect(entryOf(preview, 2).createCategoryName, isNull);
  });

  test('Alipay blank refunds create 退款 and named 充值缴费 stays daily', () {
    final preview = parse(
      [
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 17:00:00', '', '迅充电', '退款-迅充电', '不计收支', '14.51', '余额', '退款成功'],
        ['2026-12-21 18:00:00', '充值缴费', '中国移动', '话费', '支出', '50.00', '余额', '交易成功'],
        ['2026-12-21 19:00:00', ' 保险 ', '平安保险', '产险保费', '支出', '88.00', '余额', '交易成功'],
      ],
      fileName: '支付宝交易明细.csv',
    );

    expect(entryOf(preview, 0).type, TransactionType.refund);
    expect(preview.rows[0].message, '将新增分类「退款」');
    expect(entryOf(preview, 0).createCategoryName, '退款');
    expect(entryOf(preview, 1).categoryId, 'daily');
    expect(entryOf(preview, 1).createCategoryName, isNull);
    expect(preview.rows[2].message, '将新增分类「保险」');
    expect(entryOf(preview, 2).createCategoryName, '保险');
  });

  test('official transfers do not create categories from bill labels', () {
    final preview = parse(
      [
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-19 10:00:00', '投资理财', '网商银行', '余额宝-转出到银行卡', '不计收支', '100.00', '中国工商银行储蓄卡(2097)', '交易成功'],
        ['2026-12-19 11:00:00', '投资理财', '中国工商银行', '余利宝-转出到银行卡', '不计收支', '80.00', '中国工商银行储蓄卡(2097)', '转出成功'],
      ],
      fileName: '支付宝交易明细.csv',
    );

    expect(preview.readyCount, 2);
    for (final row in preview.rows) {
      expect(row.entry!.type, TransactionType.transfer);
      expect(row.entry!.categoryId, 'other');
      expect(row.entry!.createCategoryName, isNull);
      expect(row.message, isNot(contains('将新增分类')));
    }
  });

  test('existing transfer category names are reused instead of creating another', () {
    final preview = parse(
      [
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-19 10:00:00', '投资理财', '网商银行', '余额宝-转出到银行卡', '不计收支', '100.00', '中国工商银行储蓄卡(2097)', '交易成功'],
      ],
      fileName: '支付宝交易明细.csv',
      categories: [
        ..._seedCategories,
        const Category(id: 'custom_invest', name: '投资理财', type: TransactionType.expense, sortOrder: 11),
      ],
    );

    expect(entryOf(preview, 0).type, TransactionType.transfer);
    expect(entryOf(preview, 0).categoryId, 'custom_invest');
    expect(entryOf(preview, 0).createCategoryName, isNull);
  });

  test('template transfers still create a filled unknown category', () {
    final preview = parse([
      ['日期', '类型', '金额', '分类', '支付方式', '转入方式', '商户'],
      ['2026-12-21', '转账', '200.00', '备用金', '微信', '现金', '取现'],
    ]);

    expect(entryOf(preview, 0).type, TransactionType.transfer);
    expect(preview.rows[0].message, '将新增分类「备用金」');
    expect(entryOf(preview, 0).createCategoryName, '备用金');
  });

  test('WeChat ride-hailing and phone top-up match transport or daily before creating 商户消费', () {
    final preview = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:30:00', '商户消费', '花小猪打车', '先乘车后付款', '支出', '18.00', '零钱', '支付成功'],
        ['2026-12-20 13:00:00', '商户消费', '广九客运段', '列车补票', '支出', '12.00', '零钱', '支付成功'],
        ['2026-12-20 14:00:00', '商户消费', '手机充值-中国移动', '50元手机话费', '支出', '50.00', '零钱', '支付成功'],
        ['2026-12-20 15:00:00', '转账', '张三', '转账备注:微信转账', '支出', '20.00', '零钱', '对方已收钱'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
    );

    expect(entryOf(preview, 0).categoryId, 'transport');
    expect(entryOf(preview, 0).createCategoryName, isNull);
    expect(entryOf(preview, 1).categoryId, 'transport');
    expect(entryOf(preview, 1).createCategoryName, isNull);
    expect(entryOf(preview, 2).categoryId, 'daily');
    expect(entryOf(preview, 2).createCategoryName, isNull);
    expect(entryOf(preview, 3).type, TransactionType.expense);
    expect(preview.rows[3].message, '将新增分类「转账」');
    expect(entryOf(preview, 3).createCategoryName, '转账');
  });

  test('existing 退款 category is reused for WeChat and Alipay refunds', () {
    final categories = [
      ..._seedCategories,
      const Category(id: 'custom_refund', name: '退款', type: TransactionType.expense, sortOrder: 11),
    ];
    final wechat = parse(
      [
        ['交易时间', '交易类型', '交易对方', '商品', '收/支', '金额(元)', '支付方式', '当前状态'],
        ['2026-12-20 12:00:00', '美团平台商户-退款', '美团平台商户', '退款', '收入', '15.90', '零钱', '已全额退款'],
      ],
      fileName: '微信支付账单流水文件.xlsx',
      categories: categories,
    );
    expect(entryOf(wechat, 0).categoryId, 'custom_refund');
    expect(entryOf(wechat, 0).createCategoryName, isNull);

    final alipay = parse(
      [
        ['交易时间', '交易分类', '交易对方', '商品说明', '收/支', '金额', '收/付款方式', '交易状态'],
        ['2026-12-21 17:00:00', '退款', '迅充电', '退款-迅充电', '不计收支', '14.51', '余额', '退款成功'],
      ],
      fileName: '支付宝交易明细.csv',
      categories: categories,
    );
    expect(entryOf(alipay, 0).categoryId, 'custom_refund');
    expect(entryOf(alipay, 0).createCategoryName, isNull);
  });

  test('GBK WeChat and Alipay CSV still create or match categories', () {
    const wechat = '''
微信支付账单明细
交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态
2026-12-21 12:30:00,商户消费,瑞幸咖啡,美式,支出,18.00,零钱,支付成功
2026-12-21 13:00:00,商户消费,街角小店,收款,支出,9.00,零钱,支付成功
''';
    const alipay = '''
导出信息：
交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态
2026-12-21 12:30:00,餐饮美食,瑞幸咖啡,美式,支出,18.00,余额,交易成功
2026-12-21 13:00:00,保险,平安保险,产险保费,支出,88.00,余额,交易成功
''';

    final wechatPreview = parser.parse(
      fileName: '微信支付账单流水文件.csv',
      table: const SpreadsheetReader()
          .read(fileName: '微信支付账单流水文件.csv', bytes: GbkText.encode(wechat))
          .requireValue,
      accounts: _accounts,
      categories: _seedCategories,
      now: now,
    );
    expect(wechatPreview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(wechatPreview.requireValue.rows[1].entry!.createCategoryName, '商户消费');

    final alipayPreview = parser.parse(
      fileName: '支付宝交易明细.csv',
      table: const SpreadsheetReader()
          .read(fileName: '支付宝交易明细.csv', bytes: GbkText.encode(alipay))
          .requireValue,
      accounts: _accounts,
      categories: _seedCategories,
      now: now,
    );
    expect(alipayPreview.requireValue.rows[0].entry!.categoryId, 'food');
    expect(alipayPreview.requireValue.rows[1].entry!.createCategoryName, '保险');
  });
}
