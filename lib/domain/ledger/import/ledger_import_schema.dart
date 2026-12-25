class LedgerImportSchema {
  static const sheetName = '账单';
  static const guideSheetName = '填写说明';
  static const templateFileName = '记账导入模板.xlsx';

  static const headers = [
    '日期',
    '类型',
    '金额',
    '分类',
    '支付方式',
    '转入方式',
    '商户',
    '备注',
  ];

  static const sampleRows = [
    ['2026-12-01', '支出', '28.00', '餐饮', '微信', '', '瑞幸咖啡', '早餐'],
    ['2026-12-02', '收入', '8000.00', '工资', '银行卡', '', '公司', '12月工资'],
    ['2026-12-03', '转账', '200.00', '其他', '微信', '现金', '', '取现'],
  ];

  static const guideLines = [
    '请在「账单」工作表按表头填写，不要改表头名称。',
    '日期：支持 2026-12-01、2026/12/01、2026-12-01 18:30，也可直接用 Excel 日期。',
    '类型：只能填 支出、收入、转账、退款。',
    '金额：单位为元，必须大于 0，最多两位小数。不要带正负号。',
    '分类：填写 App 里已有的分类名。内置分类即使改名，仍可用原来的名称导入。留空时，支出记为「其他」，收入记为「其他收入」。',
    '支付方式：填写 App 里已有的支付方式名。留空时默认现金，若已删除现金则记到第一个支付方式。',
    '转入方式：只有转账需要填写，且不能和支付方式相同。',
    '旧表格如果仍写着账户、转入账户，也可以继续导入。',
    '商户、备注：可以不填。',
    '也支持直接导入微信支付、支付宝导出的 Excel。无法识别的行会在预览里标出，不会写入账本。',
    '交易关闭、已关闭的账单不计入收支，对应退款也会一起跳过。',
    '同一笔账单重复导入时会自动跳过。',
  ];

  static const aliases = <String, List<String>>{
    'date': ['日期', '时间', '交易时间', '交易创建时间', '付款时间', '记账日期', 'date', 'datetime'],
    'direction': ['收支', '收/支', '收支类型'],
    'type': ['类型', 'type'],
    'amount': ['金额', '金额(元)', '金额（元）', '交易金额', 'amount'],
    'category': ['分类', '交易分类', '类别', 'category'],
    'account': ['支付方式', '账户', '收/付款方式', '付款方式', '资金账户', 'account'],
    'counterAccount': ['转入方式', '转入账户', '对方账户', 'counteraccount'],
    'merchant': ['商户', '交易对方', '对方', '商品', '商品名称', '商品说明', 'merchant'],
    'note': ['备注', '说明', '商品', '商品说明', 'note'],
    'status': ['当前状态', '交易状态', '状态'],
    'externalId': ['交易单号', '交易号', '交易订单号', '商家订单号'],
    'tradeType': ['交易类型'],
  };
}

String normalizeImportHeader(String raw) {
  return raw
      .trim()
      .toLowerCase()
      .replaceAll(' ', '')
      .replaceAll('\u3000', '')
      .replaceAll('（', '(')
      .replaceAll('）', ')');
}
