import 'package:bookkeeping/application/capture/capture_commands.dart';
import 'package:bookkeeping/core/result/result.dart';
import 'package:bookkeeping/core/time/clock.dart';
import 'package:bookkeeping/domain/capture/entities/capture_input.dart';
import 'package:bookkeeping/domain/capture/entities/model_settings.dart';
import 'package:bookkeeping/domain/capture/entities/parsed_bill.dart';
import 'package:bookkeeping/domain/capture/entities/recognized_text.dart';
import 'package:bookkeeping/domain/capture/ports/bill_model_recognizer.dart';
import 'package:bookkeeping/domain/capture/ports/capture_file_store.dart';
import 'package:bookkeeping/domain/capture/ports/text_recognizer.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_model_settings_store.dart';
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

class _FakeModelRecognizer implements BillModelRecognizer {
  var called = false;

  @override
  Future<Result<ParsedBill>> recognize({
    required String imagePath,
    required DateTime fallbackTime,
    RecognizedText? ocrText,
  }) async {
    called = true;
    return Success(
      ParsedBill(
        type: TransactionType.expense,
        amount: Money.fromFen(2082),
        merchant: '淘宝闪购',
        occurredAt: DateTime(2026, 12, 21, 11, 2, 9),
        channel: '支付宝',
        confidence: 0.92,
        rawText: 'model',
        categoryHint: '餐饮美食',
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

  test('uses model recognition when model settings are ready', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final files = _FakeFileStore();
    final model = _FakeModelRecognizer();
    final ingest = IngestCapture(
      repository: repo,
      recognizer: _FakeRecognizer(),
      fileStore: files,
      clock: FixedClock(DateTime(2026, 12, 22, 12)),
      settingsStore: InMemoryModelSettingsStore(
        const ModelSettings(
          enabled: true,
          baseUrl: 'https://example.com/v1',
          apiKey: 'test',
          model: 'demo',
        ),
      ),
      modelRecognizer: model,
    );

    final result = await ingest.call(
      CaptureInput(
        sourceType: CaptureSourceType.gallery,
        imagePath: 'shot.png',
        capturedAt: DateTime(2026, 12, 22, 12),
        fingerprint: 'model-shot',
      ),
    );

    expect(model.called, isTrue);
    expect(result.isSuccess, isTrue);
    expect(result.requireValue.transaction?.merchant, '淘宝闪购');
    expect(result.requireValue.transaction?.amount.fen, 2082);
    expect(result.requireValue.transaction?.categoryId, 'food');
  });

  test('camera capture posts with camera source and photo wording', () async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final ingest = IngestCapture(
      repository: repo,
      recognizer: _FakeRecognizer(),
      fileStore: _FakeFileStore(),
      clock: FixedClock(DateTime(2026, 12, 22, 12)),
    );

    final first = await ingest.call(
      CaptureInput(
        sourceType: CaptureSourceType.camera,
        imagePath: 'camera.jpg',
        capturedAt: DateTime(2026, 12, 22, 12),
        fingerprint: 'camera-shot',
      ),
    );
    expect(first.isSuccess, isTrue);
    expect(first.requireValue.transaction?.source, EntrySource.camera);
    expect(first.requireValue.transaction?.note, '来自拍照识别');

    final duplicate = await ingest.call(
      CaptureInput(
        sourceType: CaptureSourceType.camera,
        imagePath: 'camera.jpg',
        capturedAt: DateTime(2026, 12, 22, 12),
        fingerprint: 'camera-shot',
      ),
    );
    expect(duplicate.isSuccess, isFalse);
    expect(duplicate.failure.message, '同一张照片已经记过账');
  });
}
