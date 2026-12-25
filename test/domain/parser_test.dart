import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/parsers/parser_registry.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registry = ParserRegistry();
  final now = DateTime(2026, 12, 22, 12);

  ResultBill parse(List<String> lines, [DateTime? fallback]) {
    final result = registry.parse(
      RecognizedText(fullText: lines.join('\n'), lines: lines),
      fallback ?? now,
    );
    expect(result.isSuccess, isTrue, reason: result.isFailure ? result.failure.message : null);
    return ResultBill(result.requireValue);
  }

  test('uses paid amount instead of original price', () {
    const text = RecognizedText(
      fullText: '支付宝\n支付成功\n瑞幸咖啡\n¥9.90\n原价 ¥16.10\n优惠 ¥6.20',
      lines: ['支付宝', '支付成功', '瑞幸咖啡', '¥9.90', '原价 ¥16.10', '优惠 ¥6.20'],
    );
    final result = registry.parse(text, now);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue.amount.fen, 990);
    expect(result.requireValue.merchant, '瑞幸咖啡');
    expect(result.requireValue.type, TransactionType.expense);
  });

  test('rejects failed payment page', () {
    const text = RecognizedText(
      fullText: '微信支付\n支付失败\n¥28.00',
      lines: ['微信支付', '支付失败', '¥28.00'],
    );
    final result = registry.parse(text, now);
    expect(result.isFailure, isTrue);
  });

  test('parses wechat pay detail with transaction id and signed amount', () {
    const lines = [
      '主页',
      '16:14',
      '当前状态',
      '|支付方式',
      '支付时间',
      '交易单号',
      '湛江烧腊',
      '收款方备注 二维码收款',
      '交易脹务',
      '扫二维码付款-给卢国荣',
      '-17.00',
      '支付成功',
      '浦发銀行储蓋卡(5931)',
      '2026年12月21日19:21:03',
      '30',
      '对订单有疑惑',
      '100010730120261221001481169061',
      'E发起群收款',
      '464',
      '|本服务由财付通提供',
      '四留言',
      'O交易详羊惰',
    ];
    final bill = parse(lines);
    expect(bill.amountFen, 1700);
    expect(bill.merchant, '湛江烧腊');
    expect(bill.channel, '微信');
    expect(bill.type, TransactionType.expense);
    expect(bill.occurredAt, DateTime(2026, 12, 21, 19, 21, 3));
  });

  test('alipay bill detail uses shop name and paid amount', () {
    final bill = parse(const [
      '账单详情',
      '同仁四季深圳大仟店S',
      '-56.65',
      '交易成功',
      '订单金额',
      '碰一下立减',
      '支付时间',
      '付款方式',
      '商品说明',
      '收款方全称',
      '59.00',
      '-2.35',
      '2026-12-22 20:52:26',
      '浦发银行储蓄卡（5931）＞',
      '宝安大仟里店',
      '拉卡拉支付股份有限公司',
      '中国银联股份有限公司',
      '同园季（深圳）餐饮文化有限公司',
    ]);
    expect(bill.amountFen, 5665);
    expect(bill.merchant, '同仁四季深圳大仟店S');
    expect(bill.channel, '支付宝');
    expect(bill.type, TransactionType.expense);
    expect(bill.needsReview, isFalse);
    expect(bill.occurredAt, DateTime(2026, 12, 22, 20, 52, 26));
  });

  test('alipay pay success ignores detail button and discount', () {
    final bill = parse(const [
      '同仁四季深圳大仟店S',
      '星期二 20:52',
      '付款成功',
      '¥56.65',
      '查看详情〉',
      '付款方式 浦发银行储蓄卡（5931）',
      '抵扣金额 碰一下立减 2.35',
    ]);
    expect(bill.amountFen, 5665);
    expect(bill.merchant, '同仁四季深圳大仟店S');
    expect(bill.channel, '支付宝');
    expect(bill.type, TransactionType.expense);
  });

  test('wechat pay notice is expense even when payee already received', () {
    final bill = parse(
      const [
        '微信支付',
        '昨天 19:22',
        '卢国荣',
        '使用浦发银行储蓄卡（5931）支付',
        '¥17.00',
        '交易状态',
        '支付成功，对方已收款',
        '查看交易详情',
      ],
      DateTime(2026, 12, 25, 14, 3),
    );
    expect(bill.amountFen, 1700);
    expect(bill.merchant, '卢国荣');
    expect(bill.channel, '微信');
    expect(bill.type, TransactionType.expense);
    expect(bill.occurredAt, DateTime(2026, 12, 24, 19, 22));
  });

  test('商品说明 label does not become merchant 说明', () {
    final bill = parse(const [
      '支付宝',
      '交易成功',
      '商品说明 美式咖啡',
      '¥18.00',
    ]);
    expect(bill.merchant, '美式咖啡');
  });

  test('收款方全称 split line uses the company name', () {
    final bill = parse(const [
      '支付宝',
      '交易成功',
      '-12.00',
      '收款方全称',
      '杭州某某餐饮有限公司',
    ]);
    expect(bill.merchant, '杭州某某餐饮有限公司');
  });

  test('order amount without paid line uses amount after instant discount', () {
    final bill = parse(const [
      '支付宝',
      '交易成功',
      '星巴克',
      '订单金额 59.00',
      '碰一下立减 -2.35',
    ]);
    expect(bill.amountFen, 5665);
    expect(bill.merchant, '星巴克');
  });

  test('parses thousands separator amount', () {
    final bill = parse(const ['支付宝', '支付成功', '房租', '¥1,280.00']);
    expect(bill.amountFen, 128000);
    expect(bill.merchant, '房租');
  });

  test('ocr yen as y still reads paid amount', () {
    final bill = parse(const [
      '同仁四季深圳大任店S',
      '付款成功',
      'y 56.65',
      '查香详情>》',
    ]);
    expect(bill.amountFen, 5665);
    expect(bill.merchant, '同仁四季深圳大任店S');
  });

  test('traditional status text is not treated as merchant', () {
    final bill = parse(const [
      '湛江烧腊',
      '当前狀态',
      '收款方备注',
      '-17.00',
      '支付成功',
      '本服务由财付通提供',
    ]);
    expect(bill.merchant, '湛江烧腊');
    expect(bill.channel, '微信');
  });

  test('garbled ui near amount does not beat real payee', () {
    final bill = parse(const [
      '微信支付',
      '卢国荣',
      '17.00',
      '交易狀态支付成功,对方已收款',
      'Q發',
    ]);
    expect(bill.merchant, '卢国荣');
    expect(bill.type, TransactionType.expense);
  });

  test('wechat receive success stays income', () {
    final bill = parse(const ['微信支付', '收款成功', '张三', '¥50.00']);
    expect(bill.type, TransactionType.income);
    expect(bill.merchant, '张三');
  });

  test('refund success stays refund', () {
    final bill = parse(const ['支付宝', '退款成功', '瑞幸咖啡', '¥9.90']);
    expect(bill.type, TransactionType.refund);
  });

  test('transfer success is transfer', () {
    final bill = parse(const ['微信支付', '转账成功', '李四', '¥100.00']);
    expect(bill.type, TransactionType.transfer);
    expect(bill.merchant, '李四');
  });

  test('unionpay still matches 云闪付', () {
    final bill = parse(const ['云闪付', '支付成功', '地铁出行', '¥4.00']);
    expect(bill.channel, '云闪付');
    expect(bill.merchant, '地铁出行');
  });

  test('vivo alipay detail ocr uses shop name instead of order amount label', () {
    final bill = parse(const [
      '14:06',
      '订单全颜',
      '碰一下立减',
      '支付时间',
      '付款方式',
      '商品说明',
      '支付奖励',
      '收单机构',
      '清算机构',
      '收款方全称',
      '账单管理',
      '账单分类',
      '标签',
      '同仁四季深圳大任店S',
      '账单洋馈',
      '-56.65',
      '59.00',
      '-2.35',
      '交易成功',
      '2026-12-22 20:52:26',
      '浦发银行储蓄卡(5931) >',
      '宝安大任里店',
      '已领取8积分>',
      '拉卡拉支付服份有限公司',
      '中国银联股份有限公司',
      '全部账单',
      '同园季(深圳)餐饮文化有限公司',
    ]);
    expect(bill.amountFen, 5665);
    expect(bill.merchant, '同仁四季深圳大任店S');
    expect(bill.channel, '支付宝');
    expect(bill.type, TransactionType.expense);
  });

  test('vivo half-size alipay detail does not use 碰一下立减 as merchant', () {
    final bill = parse(const [
      '14:06',
      '订单金额',
      '碰一下立减',
      '支付时间',
      '付款方式',
      '商品说明',
      '收款方全称',
      '账单管理',
      '同仁四季深圳大任店S',
      '账单译婧',
      '-56.65',
      '59.00',
      '-2.35',
      '交易成功',
      '2026-12-22 20:52:26',
      '宝安太仔里店',
      '全部账单',
    ]);
    expect(bill.merchant, '同仁四季深圳大任店S');
    expect(bill.channel, '支付宝');
    expect(bill.amountFen, 5665);
  });

  test('vivo wechat notice jpeg ocr keeps payee 卢国荣', () {
    final bill = parse(
      const [
        '14:03',
        '查香明细',
        '日报设置',
        '日振設置',
        '卢国荣',
        '微信支付',
        '使用浦发银行储蓄卡(5931) 支付',
        '¥17.00',
        '交易状态 支付成功,对方已收款',
        '昨天 19:22',
      ],
      DateTime(2026, 12, 25, 14, 3),
    );
    expect(bill.merchant, '卢国荣');
    expect(bill.channel, '微信');
    expect(bill.type, TransactionType.expense);
    expect(bill.amountFen, 1700);
  });

  test('iphone wechat notice camera ocr strips icon digits before payee', () {
    final bill = parse(
      const [
        '14:03',
        ':!!令E',
        'Q受',
        '<1',
        '微信支付',
        '查着明细',
        '日根设置',
        '昨天 19:22',
        '6 卢国荣',
        '便用溝发银行储蓄卡(5931) 支付',
        '17.00',
        '支付成功,对方已收款',
        '交易状态',
        '查看交易详情',
      ],
      DateTime(2026, 12, 25, 14, 3),
    );
    expect(bill.merchant, '卢国荣');
    expect(bill.channel, '微信');
    expect(bill.type, TransactionType.expense);
    expect(bill.amountFen, 1700);
  });

  test('ocr 付款成功 as 付散成功 still counts as expense', () {
    final bill = parse(const [
      '同仁四季深圳大仔店S',
      '星期二 20:52',
      '付散成功',
      'y 56.65',
      '抵扣金额碰一下立减 2.35',
    ]);
    expect(bill.amountFen, 5665);
    expect(bill.merchant, '同仁四季深圳大仔店S');
    expect(bill.channel, '支付宝');
    expect(bill.type, TransactionType.expense);
  });
}

class ResultBill {
  ResultBill(this._bill);
  final dynamic _bill;

  int get amountFen => _bill.amount.fen as int;
  String get merchant => _bill.merchant as String;
  String get channel => _bill.channel as String;
  TransactionType get type => _bill.type as TransactionType;
  bool get needsReview => _bill.needsReview as bool;
  DateTime get occurredAt => _bill.occurredAt as DateTime;
}
