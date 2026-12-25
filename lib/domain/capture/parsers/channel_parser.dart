import '../../../core/error/app_failure.dart';
import '../../../core/result/result.dart';
import '../entities/parsed_bill.dart';
import '../entities/recognized_text.dart';
import 'bill_parser.dart';
import 'parse_support.dart';

class ChannelBillParser implements BillParser {
  const ChannelBillParser({
    required this.id,
    required this.channel,
    required this.markers,
  });

  @override
  final String id;
  final String channel;
  final List<String> markers;

  @override
  bool canParse(RecognizedText text) {
    return markers.any(text.fullText.contains);
  }

  @override
  Result<ParsedBill> parse(RecognizedText text, DateTime fallbackTime) {
    if (ParseSupport.containsAny(text.fullText, ParseSupport.failWords)) {
      return const Failure(AppFailure(FailureCode.parseFailed, '这不是一笔已完成的支付'));
    }
    final type = ParseSupport.detectType(text.fullText);
    if (type == null) {
      return const Failure(AppFailure(FailureCode.parseFailed, '没有识别到支付结果'));
    }
    final amount = ParseSupport.extractPaidAmount(text);
    if (amount is Failure) {
      return Failure(amount.failure);
    }
    final merchant = ParseSupport.extractMerchant(text, channel);
    final occurredAt = ParseSupport.extractTime(text, fallbackTime);
    final paid = amount.requireValue;
    final weakMerchant = merchant == channel || !ParseSupport.looksLikeMerchant(merchant);
    return Success(
      ParsedBill(
        type: type,
        amount: paid,
        merchant: merchant,
        occurredAt: occurredAt,
        channel: channel,
        confidence: weakMerchant ? 0.62 : 0.86,
        rawText: text.fullText,
        needsReview: weakMerchant,
        reviewReason: weakMerchant ? '没有识别到商户名' : null,
      ),
    );
  }
}
