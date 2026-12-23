import '../../../core/result/result.dart';
import '../entities/parsed_bill.dart';
import '../entities/recognized_text.dart';

abstract class BillModelRecognizer {
  Future<Result<ParsedBill>> recognize({
    required String imagePath,
    required DateTime fallbackTime,
    RecognizedText? ocrText,
  });
}
