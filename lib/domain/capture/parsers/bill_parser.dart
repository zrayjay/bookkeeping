import '../../../core/result/result.dart';
import '../entities/parsed_bill.dart';
import '../entities/recognized_text.dart';

abstract class BillParser {
  String get id;
  bool canParse(RecognizedText text);
  Result<ParsedBill> parse(RecognizedText text, DateTime fallbackTime);
}
