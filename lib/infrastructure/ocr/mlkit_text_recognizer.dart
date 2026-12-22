import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart' as mlkit;

import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../domain/capture/entities/recognized_text.dart';
import '../../domain/capture/ports/text_recognizer.dart';

class MlKitTextRecognizer implements TextRecognizer {
  MlKitTextRecognizer()
      : _recognizer = mlkit.TextRecognizer(script: mlkit.TextRecognitionScript.chinese);

  final mlkit.TextRecognizer _recognizer;

  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    try {
      final input = mlkit.InputImage.fromFilePath(imagePath);
      final result = await _recognizer.processImage(input);
      final lines = result.blocks
          .expand((block) => block.lines)
          .map((line) => line.text.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      if (lines.isEmpty && result.text.trim().isEmpty) {
        return const Failure(AppFailure(FailureCode.ocrFailed, '没有识别到文字'));
      }
      return Success(
        RecognizedText(
          fullText: result.text,
          lines: lines.isEmpty ? result.text.split('\n') : lines,
        ),
      );
    } catch (error) {
      return Failure(AppFailure(FailureCode.ocrFailed, '文字识别失败：$error'));
    }
  }

  Future<void> dispose() => _recognizer.close();
}
