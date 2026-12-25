import 'package:bookkeeping/application/capture/capture_batch.dart';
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

class _PathRecognizer implements TextRecognizer {
  @override
  Future<Result<RecognizedText>> recognize(String imagePath) async {
    if (imagePath.contains('bad')) {
      return const Success(RecognizedText(fullText: '无法识别的图片', lines: ['无法识别的图片']));
    }
    if (imagePath.contains('review')) {
      return const Success(
        RecognizedText(
          fullText: '微信支付\n支付成功\n¥9.90',
          lines: ['微信支付', '支付成功', '¥9.90'],
        ),
      );
    }
    final amount = imagePath.contains('b') ? '16.00' : '28.00';
    final merchant = imagePath.contains('b') ? '全家便利店' : '瑞幸咖啡';
    return Success(
      RecognizedText(
        fullText: '微信支付\n支付成功\n$merchant\n¥$amount',
        lines: ['微信支付', '支付成功', merchant, '¥$amount'],
      ),
    );
  }
}

class _FakeFileStore implements CaptureFileStore {
  @override
  Future<String> persistTempCopy(String sourcePath) async => 'temp-$sourcePath';

  @override
  Future<void> deleteIfExists(String path) async {}
}

CaptureInput _input(String path, String fingerprint) {
  return CaptureInput(
    sourceType: CaptureSourceType.gallery,
    imagePath: path,
    capturedAt: DateTime(2026, 12, 22, 12),
    fingerprint: fingerprint,
  );
}

void main() {
  late InMemoryLedgerRepository repo;
  late IngestCaptureBatch batch;

  setUp(() async {
    repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    batch = IngestCaptureBatch(
      IngestCapture(
        repository: repo,
        recognizer: _PathRecognizer(),
        fileStore: _FakeFileStore(),
        clock: FixedClock(DateTime(2026, 12, 22, 12)),
      ),
    );
  });

  test('batch posts distinct screenshots and keeps single-image wording for one file', () async {
    final single = await batch.call([_input('shot-a.png', 'a')]);
    expect(single.posted, 1);
    expect(single.message, '已记 ¥28.00 · 瑞幸咖啡');

    final many = await batch.call([_input('shot-b.png', 'b')]);
    expect(many.posted, 1);
    expect((await repo.listTransactions()).length, 2);
  });

  test('same screenshot twice in one batch counts the second as duplicate', () async {
    final summary = await batch.call([
      _input('shot-a.png', 'same'),
      _input('shot-a-copy.png', 'same'),
    ]);

    expect(summary.posted, 1);
    expect(summary.duplicates, 1);
    expect(summary.message, '已处理 2 张：入账 1 笔，重复 1 张');
    expect((await repo.listTransactions()).length, 1);
  });

  test('one failed screenshot does not stop the rest of the batch', () async {
    final summary = await batch.call([
      _input('bad.png', 'bad'),
      _input('shot-b.png', 'b'),
    ]);

    expect(summary.failed, 1);
    expect(summary.posted, 1);
    expect(summary.message, '已处理 2 张：入账 1 笔，失败 1 张');
    expect((await repo.listTransactions()).single.merchant, '全家便利店');
  });

  test('batch processes at most 9 screenshots and reports the skipped rest', () async {
    final inputs = [
      for (var i = 0; i < 11; i++) _input(i.isEven ? 'shot-a-$i.png' : 'shot-b-$i.png', 'fp-$i'),
    ];
    final progress = <String>[];
    final summary = await batch.call(
      inputs,
      onProgress: (current, total) => progress.add('$current/$total'),
    );

    expect(summary.processed, 9);
    expect(summary.skipped, 2);
    expect(summary.message, contains('一次最多识别 9 张，已跳过其余 2 张'));
    expect(progress.first, '1/9');
    expect(progress.last, '9/9');
    expect((await repo.listTransactions()).length + (await repo.listPendingDrafts()).length, 9);
  });

  test('empty batch reports that nothing usable was recognized', () async {
    final summary = await batch.call(const []);
    expect(summary.processed, 0);
    expect(summary.message, '没有识别到可用截图');
    expect(await repo.listTransactions(), isEmpty);
  });

  test('unreadable files are counted as failures and do not invent ledger rows', () async {
    final summary = await batch.call(const [], unreadable: 2);
    expect(summary.processed, 2);
    expect(summary.failed, 2);
    expect(summary.message, '已处理 2 张：失败 2 张');
    expect(await repo.listTransactions(), isEmpty);
  });

  test('a single unreadable screenshot keeps a clear failure message', () async {
    final summary = await batch.call(const [], unreadable: 1);
    expect(summary.failed, 1);
    expect(summary.message, '截图读取失败');
  });

  test('a single unreadable camera photo uses photo wording', () async {
    final summary = await batch.call(const [], unreadable: 1, camera: true);
    expect(summary.failed, 1);
    expect(summary.message, '照片读取失败');
  });

  test('same amount screenshots in one batch send the later one to inbox', () async {
    final summary = await batch.call([
      _input('shot-a.png', 'first'),
      _input('shot-a-2.png', 'second'),
    ]);

    expect(summary.posted, 1);
    expect(summary.drafted, 1);
    expect(summary.hasDrafts, isTrue);
    expect(summary.message, '已处理 2 张：入账 1 笔，待确认 1 笔');
    expect((await repo.listPendingDrafts()).single.reason, '发现金额和时间接近的已有记录');
  });

  test('a single uncertain screenshot keeps the old draft wording', () async {
    final summary = await batch.call([_input('review.png', 'review')]);
    expect(summary.drafted, 1);
    expect(summary.hasDrafts, isTrue);
    expect(summary.message, '已放入待确认：没有识别到商户名');
  });

  test('already posted screenshot is reported as duplicate on the next batch', () async {
    await batch.call([_input('shot-a.png', 'again')]);
    final summary = await batch.call([_input('shot-a.png', 'again')]);
    expect(summary.duplicates, 1);
    expect(summary.message, '同一张截图已经记过账');
    expect((await repo.listTransactions()).length, 1);
  });

  test('batch keeps selection order and continues after a middle failure', () async {
    final summary = await batch.call([
      _input('shot-a.png', 'order-a'),
      _input('bad.png', 'order-bad'),
      _input('shot-b.png', 'order-b'),
    ]);

    expect(summary.posted, 2);
    expect(summary.failed, 1);
    final merchants = (await repo.listTransactions()).map((item) => item.merchant).toList();
    expect(merchants, containsAll(['瑞幸咖啡', '全家便利店']));
  });

  test('readable files plus unreadable files still respect the 9 image cap', () async {
    final inputs = [
      for (var i = 0; i < 8; i++) _input(i.isEven ? 'shot-a-$i.png' : 'shot-b-$i.png', 'cap-$i'),
    ];
    final summary = await batch.call(inputs, unreadable: 3);

    expect(summary.processed, 9);
    expect(summary.skipped, 2);
    expect(summary.failed, 1);
    expect(summary.message, contains('一次最多识别 9 张'));
  });

  test('mixed batch reports posted, drafted, duplicate and failed together', () async {
    final summary = await batch.call([
      _input('shot-a.png', 'mix-a'),
      _input('review.png', 'mix-review'),
      _input('bad.png', 'mix-bad'),
      _input('shot-a-copy.png', 'mix-a'),
    ]);

    expect(summary.posted, 1);
    expect(summary.drafted, 1);
    expect(summary.failed, 1);
    expect(summary.duplicates, 1);
    expect(summary.hasDrafts, isTrue);
    expect(summary.message, '已处理 4 张：入账 1 笔，待确认 1 笔，重复 1 张，失败 1 张');
    expect((await repo.listTransactions()).single.merchant, '瑞幸咖啡');
    expect((await repo.listPendingDrafts()).single.reason, '没有识别到商户名');
  });

  test('an unexpected ingest crash does not stop later screenshots', () async {
    final crashing = IngestCaptureBatch(
      _ThrowingIngest(
        repository: repo,
        recognizer: _PathRecognizer(),
        fileStore: _FakeFileStore(),
        clock: FixedClock(DateTime(2026, 12, 22, 12)),
      ),
    );
    final summary = await crashing.call([
      _input('throw.png', 'throw-1'),
      _input('shot-b.png', 'throw-b'),
    ]);

    expect(summary.failed, 1);
    expect(summary.posted, 1);
    expect(summary.message, '已处理 2 张：入账 1 笔，失败 1 张');
    expect((await repo.listTransactions()).single.merchant, '全家便利店');
  });
}

class _ThrowingIngest extends IngestCapture {
  _ThrowingIngest({
    required super.repository,
    required super.recognizer,
    required super.fileStore,
    required super.clock,
  });

  @override
  Future<Result<IngestResult>> call(CaptureInput input) {
    if (input.imagePath.contains('throw')) {
      throw StateError('boom');
    }
    return super.call(input);
  }
}
