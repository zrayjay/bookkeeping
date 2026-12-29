import 'package:bookkeeping/infrastructure/import/gbk_text.dart';
import 'package:bookkeeping/infrastructure/import/spreadsheet_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('roundtrips WeChat and Alipay GBK CSV text', () {
    const wechat = '微信支付账单明细\n交易时间,金额(元)\n2026-12-21 12:30:00,18.00\n瑞幸咖啡';
    const alipay = '导出信息：\n交易时间,金额\n2026-12-21 12:30:00,18.00\n餐饮美食';

    expect(GbkText.decode(GbkText.encode(wechat)), wechat);
    expect(GbkText.decode(GbkText.encode(alipay)), alipay);
  });

  test('SpreadsheetReader decodes GBK CSV bytes', () {
    const csv = '交易时间,交易对方,金额\n2026-12-21 12:30:00,瑞幸咖啡,18.00\n';
    final table = const SpreadsheetReader().read(
      fileName: '微信支付账单流水文件.csv',
      bytes: GbkText.encode(csv),
    );

    expect(table.isSuccess, isTrue);
    expect(table.requireValue.rows.first, containsAll(['交易时间', '交易对方', '金额']));
    expect(table.requireValue.rows[1], contains('瑞幸咖啡'));
  });
}
