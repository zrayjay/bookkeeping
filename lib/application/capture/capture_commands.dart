import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/capture/entities/capture_input.dart';
import '../../domain/capture/parsers/parser_registry.dart';
import '../../domain/capture/policies/posting_policy.dart';
import '../../domain/capture/ports/capture_file_store.dart';
import '../../domain/capture/ports/text_recognizer.dart';
import '../../domain/capture/services/categorizer.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/deduper.dart';

class IngestResult {
  const IngestResult.posted(this.transaction)
      : draft = null,
        message = '已入账';

  const IngestResult.drafted(this.draft)
      : transaction = null,
        message = '已放入待确认';

  final LedgerTransaction? transaction;
  final CaptureDraft? draft;
  final String message;
}

class IngestCapture {
  IngestCapture({
    required LedgerRepository repository,
    required TextRecognizer recognizer,
    required CaptureFileStore fileStore,
    required Clock clock,
    ParserRegistry? parserRegistry,
    PostingPolicy? postingPolicy,
    this.mode = PostingMode.smart,
    Uuid? uuid,
  })  : _repository = repository,
        _recognizer = recognizer,
        _fileStore = fileStore,
        _clock = clock,
        _parserRegistry = parserRegistry ?? ParserRegistry(),
        _postingPolicy = postingPolicy ?? const PostingPolicy(),
        _categorizer = Categorizer(repository),
        _deduper = Deduper(repository),
        _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final TextRecognizer _recognizer;
  final CaptureFileStore _fileStore;
  final Clock _clock;
  final ParserRegistry _parserRegistry;
  final PostingPolicy _postingPolicy;
  final Categorizer _categorizer;
  final Deduper _deduper;
  final PostingMode mode;
  final Uuid _uuid;

  Future<Result<IngestResult>> call(CaptureInput input) async {
    String? tempPath;
    try {
      tempPath = await _fileStore.persistTempCopy(input.imagePath);
      final recognized = await _recognizer.recognize(tempPath);
      if (recognized is Failure) {
        return Failure(recognized.failure);
      }
      final parsed = _parserRegistry.parse(recognized.requireValue, input.capturedAt);
      if (parsed is Failure) {
        return Failure(parsed.failure);
      }
      final bill = parsed.requireValue;
      final accounts = await _repository.listAccounts();
      final categories = await _repository.listCategories();
      final account = accounts.firstWhere(
        (item) => item.name == bill.channel,
        orElse: () => accounts.first,
      );
      final categoryId = await _categorizer.resolve(
        merchant: bill.merchant,
        type: bill.type,
        categories: categories,
      );
      final exact = await _deduper.isExactDuplicate(input.fingerprint);
      final suspected = await _deduper.findSuspectedDuplicate(
        amountFen: bill.amount.fen,
        occurredAt: bill.occurredAt,
      );
      final decision = _postingPolicy.decide(
        bill: bill,
        mode: mode,
        exactDuplicate: exact,
        suspectedDuplicate: suspected != null,
      );

      if (!decision.shouldPost) {
        if (exact) {
          return const Failure(AppFailure(FailureCode.duplicateSuspected, '同一张截图已经记过账'));
        }
        final draft = CaptureDraft(
          id: _uuid.v4(),
          type: bill.type,
          amount: bill.amount,
          occurredAt: bill.occurredAt,
          accountId: account.id,
          categoryId: categoryId,
          merchant: bill.merchant,
          note: '来自截图识别',
          source: EntrySource.screenshot,
          fingerprint: input.fingerprint,
          rawText: bill.rawText,
          reason: decision.reason ?? '需要确认',
          status: DraftStatus.pending,
          createdAt: _clock.now(),
        );
        await _repository.saveDraft(draft);
        return Success(IngestResult.drafted(draft));
      }

      final now = _clock.now();
      final tx = LedgerTransaction(
        id: _uuid.v4(),
        type: bill.type,
        amount: bill.amount,
        occurredAt: bill.occurredAt,
        accountId: account.id,
        categoryId: categoryId,
        merchant: bill.merchant,
        note: '来自截图识别',
        source: EntrySource.screenshot,
        fingerprint: input.fingerprint,
        createdAt: now,
        updatedAt: now,
      );
      await _repository.saveTransaction(tx);
      return Success(IngestResult.posted(tx));
    } on AppFailure catch (failure) {
      return Failure(failure);
    } catch (error) {
      return Failure(AppFailure(FailureCode.captureFailed, '截图识别失败：$error'));
    } finally {
      if (tempPath != null) {
        await _fileStore.deleteIfExists(tempPath);
      }
    }
  }
}

class ConfirmDraft {
  ConfirmDraft(this._repository, this._clock, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final Clock _clock;
  final Uuid _uuid;

  Future<Result<LedgerTransaction>> call(CaptureDraft draft) async {
    final now = _clock.now();
    final tx = LedgerTransaction(
      id: _uuid.v4(),
      type: draft.type,
      amount: draft.amount,
      occurredAt: draft.occurredAt,
      accountId: draft.accountId,
      categoryId: draft.categoryId,
      merchant: draft.merchant,
      note: draft.note,
      source: draft.source,
      fingerprint: draft.fingerprint,
      createdAt: now,
      updatedAt: now,
    );
    await _repository.saveTransaction(tx);
    await _repository.rememberCategory(draft.merchant, draft.categoryId);
    await _repository.deleteDraft(draft.id);
    return Success(tx);
  }
}

class DiscardDraft {
  DiscardDraft(this._repository);
  final LedgerRepository _repository;

  Future<void> call(String id) => _repository.deleteDraft(id);
}
