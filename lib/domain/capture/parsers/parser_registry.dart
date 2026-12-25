import '../../../core/error/app_failure.dart';
import '../../../core/result/result.dart';
import '../entities/parsed_bill.dart';
import '../entities/recognized_text.dart';
import 'bill_parser.dart';
import 'channel_parser.dart';

class ParserRegistry {
  ParserRegistry({List<BillParser>? parsers})
      : _parsers = parsers ??
            const [
              ChannelBillParser(
                id: 'wechat',
                channel: '微信',
                markers: ['微信', '微信支付', 'WeChat', '财付通'],
              ),
              ChannelBillParser(
                id: 'alipay',
                channel: '支付宝',
                markers: ['支付宝', 'Alipay', '花呗', '碰一下', '账单详情', '全部账单', '收单机构'],
              ),
              ChannelBillParser(
                id: 'unionpay',
                channel: '云闪付',
                markers: ['云闪付'],
              ),
              ChannelBillParser(
                id: 'generic',
                channel: '其他',
                markers: [],
              ),
            ];

  final List<BillParser> _parsers;

  Result<ParsedBill> parse(RecognizedText text, DateTime fallbackTime) {
    for (final parser in _parsers) {
      if (parser.id == 'generic') {
        continue;
      }
      if (parser.canParse(text)) {
        return parser.parse(text, fallbackTime);
      }
    }
    final generic = _parsers.firstWhere((parser) => parser.id == 'generic');
    final result = generic.parse(text, fallbackTime);
    if (result.isFailure) {
      return const Failure(AppFailure(FailureCode.parseFailed, '没有识别到可用的支付信息'));
    }
    return result;
  }
}
