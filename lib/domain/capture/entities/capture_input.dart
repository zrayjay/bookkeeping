import '../../ledger/entities/ledger_enums.dart';

class CaptureInput {
  const CaptureInput({
    required this.sourceType,
    required this.imagePath,
    required this.capturedAt,
    required this.fingerprint,
  });

  final CaptureSourceType sourceType;
  final String imagePath;
  final DateTime capturedAt;
  final String fingerprint;
}
