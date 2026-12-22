import 'package:bookkeeping/application/capture/capture_commands.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/capture_input.dart';
import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/ports/capture_file_store.dart';
import 'package:bookkeeping/domain/capture/ports/text_recognizer.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRecognizer implements TextRecognizer {
  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    return const Success(
      RecognizedText(
        fullText: '微信支付\n支付成功\n瑞幸咖啡\n¥28.00',
        lines: ['微信支付', '支付成功', '瑞幸咖啡', '¥28.00'],
      ),
    );
  }
}

class _FakeFileStore implements CaptureFileStore {
  final deleted = <String>[];

  @override
  Future<String> persistTempCopy(String sourcePath) async => 'temp-$sourcePath';

  @override
  Future<void> deleteIfExists(String path) async {
    deleted.add(path);
  }
}

void main() {
  test('posts a confident screenshot and deletes temp file', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final files = _FakeFileStore();
    final ingest = IngestCapture(
      repository: repo,
      recognizer: _FakeRecognizer(),
      fileStore: files,
      clock: FixedClock(DateTime(2026, 12, 22, 12)),
    );

    final result = await ingest.call(
      CaptureInput(
        sourceType: CaptureSourceType.gallery,
        imagePath: 'shot.png',
        capturedAt: DateTime(2026, 12, 22, 12),
        fingerprint: 'abc',
      ),
    );

    expect(result.isSuccess, isTrue);
    expect(result.requireValue.transaction?.amount.fen, 2800);
    expect(files.deleted, ['temp-shot.png']);
    expect((await repo.listTransactions()).length, 1);
  });
}
