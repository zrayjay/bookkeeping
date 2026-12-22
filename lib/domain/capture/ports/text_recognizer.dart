import '../../../core/result/result.dart';
import '../entities/recognized_text.dart';

abstract class TextRecognizer {
  Future<Result<RecognizedText>> recognize(String imagePath);
}
