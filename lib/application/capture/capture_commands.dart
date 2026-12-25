import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/capture_copy.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/capture/entities/capture_input.dart';
import '../../domain/capture/entities/parsed_bill.dart';
import '../../domain/capture/entities/recognized_text.dart';
import '../../domain/capture/parsers/parser_registry.dart';
import '../../domain/capture/policies/posting_policy.dart';
import '../../domain/capture/ports/bill_model_recognizer.dart';
import '../../domain/capture/ports/capture_file_store.dart';
import '../../domain/capture/ports/model_settings_store.dart';
import '../../domain/capture/ports/text_recognizer.dart';
import '../../domain/capture/services/categorizer.dart';
import '../../core/time/local_time.dart';
import '../../domain/ledger/entities/account.dart';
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
    ModelSettingsStore? settingsStore,
    BillModelRecognizer? modelRecognizer,
    this.mode = PostingMode.smart,
    Uuid? uuid,
  })  : _repository = repository,
        _recognizer = recognizer,
        _fileStore = fileStore,
        _clock = clock,
        _parserRegistry = parserRegistry ?? ParserRegistry(),
        _postingPolicy = postingPolicy ?? const PostingPolicy(),
        _settingsStore = settingsStore,
        _modelRecognizer = modelRecognizer,
        _categorizer = Categorizer(repository),
        _deduper = Deduper(repository),
        _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final TextRecognizer _recognizer;
  final CaptureFileStore _fileStore;
  final Clock _clock;
  final ParserRegistry _parserRegistry;
  final PostingPolicy _postingPolicy;
  final ModelSettingsStore? _settingsStore;
  final BillModelRecognizer? _modelRecognizer;
  final Categorizer _categorizer;
  final Deduper _deduper;
  final PostingMode mode;
  final Uuid _uuid;

  Future<Result<IngestResult>> call(CaptureInput input) async {
    String? tempPath;
    try {
      await AppLog.info('capture', '开始识别${captureNoun(input.sourceType)}');
      tempPath = await _fileStore.persistTempCopy(input.imagePath);
      final parsed = await _recognizeBill(tempPath, input.capturedAt);
      if (parsed is Failure<ParsedBill>) {
        await AppLog.warn('capture', parsed.failure.message);
        final recovered = await _draftFromFailedParse(
          input,
          parsed.failure.message,
          imagePath: tempPath,
        );
        if (recovered != null) {
          return Success(IngestResult.drafted(recovered));
        }
        return Failure(parsed.failure);
      }
      var bill = parsed.requireValue;
      if (bill.amount.fen <= 0) {
        return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
      }
      if (isAfterToday(bill.occurredAt, _clock.now())) {
        bill = ParsedBill(
          type: bill.type,
          amount: bill.amount,
          merchant: bill.merchant,
          occurredAt: input.capturedAt,
          channel: bill.channel,
          confidence: bill.confidence,
          rawText: bill.rawText,
          needsReview: true,
          reviewReason: '识别日期超过今天，请确认',
          categoryHint: bill.categoryHint,
        );
      }
      final accounts = await _repository.listAccounts();
      if (accounts.isEmpty) {
        return const Failure(AppFailure(FailureCode.invalidAccount, '请先添加支付方式'));
      }
      final categories = await _repository.listCategories();
      final account = resolveChannelAccount(accounts, bill.channel);
      final categoryId = await _categorizer.resolve(
        merchant: bill.merchant,
        type: bill.type,
        categories: categories,
        categoryHint: bill.categoryHint,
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
        suspectedDuplicate: suspected,
        sourceType: input.sourceType,
      );

      if (!decision.shouldPost) {
        if (exact) {
          final duplicate = captureDuplicateMessage(input.sourceType);
          await AppLog.warn('capture', duplicate);
          return Failure(AppFailure(FailureCode.duplicateSuspected, duplicate));
        }
        final draft = CaptureDraft(
          id: _uuid.v4(),
          type: bill.type,
          amount: bill.amount,
          occurredAt: bill.occurredAt,
          accountId: account.id,
          categoryId: categoryId,
          merchant: bill.merchant,
          note: captureNote(input.sourceType),
          source: captureEntrySource(input.sourceType),
          fingerprint: input.fingerprint,
          rawText: bill.rawText,
          reason: decision.reason ?? '需要确认',
          status: DraftStatus.pending,
          createdAt: _clock.now(),
        );
        await _repository.saveDraft(draft);
        await AppLog.info('capture', '${captureNoun(input.sourceType)}已放入待确认', detail: draft.reason);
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
        note: captureNote(input.sourceType),
        source: captureEntrySource(input.sourceType),
        fingerprint: input.fingerprint,
        createdAt: now,
        updatedAt: now,
      );
      await _repository.saveTransaction(tx);
      if (tx.merchant.trim().isNotEmpty && tx.merchant != '未填写商户') {
        await _repository.rememberCategory(tx.merchant, tx.categoryId);
      }
      await AppLog.info('capture', '${captureNoun(input.sourceType)}已入账 ${tx.amount.formatYuan()}');
      return Success(IngestResult.posted(tx));
    } on AppFailure catch (failure) {
      await AppLog.warn('capture', failure.message);
      return Failure(failure);
    } catch (error, stack) {
      await AppLog.error('capture', '${captureNoun(input.sourceType)}识别失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.captureFailed, captureRecognizeFailureMessage(input.sourceType, error)));
    } finally {
      if (tempPath != null) {
        await _fileStore.deleteIfExists(tempPath);
      }
    }
  }

  Future<Result<ParsedBill>> _recognizeBill(String imagePath, DateTime capturedAt) async {
    final settings = await _settingsStore?.load();
    final useModel = settings?.isReady == true && _modelRecognizer != null;
    RecognizedText? ocrText;
    final recognized = await _recognizer.recognize(imagePath);
    if (recognized is Success<RecognizedText>) {
      ocrText = recognized.value;
    } else if (!useModel) {
      return Failure(recognized.failure);
    }

    if (useModel) {
      final modelResult = await _modelRecognizer.recognize(
        imagePath: imagePath,
        fallbackTime: capturedAt,
        ocrText: ocrText,
      );
      if (modelResult is Success<ParsedBill>) {
        return modelResult;
      }
      if (ocrText != null) {
        final local = _parserRegistry.parse(ocrText, capturedAt);
        if (local is Success<ParsedBill>) {
          return local;
        }
      }
      return modelResult;
    }
    return _parserRegistry.parse(ocrText!, capturedAt);
  }

  Future<CaptureDraft?> _draftFromFailedParse(
    CaptureInput input,
    String reason, {
    required String imagePath,
  }) async {
    final exact = await _deduper.isExactDuplicate(input.fingerprint);
    if (exact) return null;
    final recognized = await _recognizer.recognize(imagePath);
    if (recognized is! Success<RecognizedText>) return null;
    final local = _parserRegistry.parse(recognized.value, input.capturedAt);
    if (local is! Success<ParsedBill> || local.value.amount.fen <= 0) return null;
    final bill = local.value;
    final accounts = await _repository.listAccounts();
    final categories = await _repository.listCategories();
    final account = resolveChannelAccount(accounts, bill.channel);
    final categoryId = await _categorizer.resolve(
      merchant: bill.merchant,
      type: bill.type,
      categories: categories,
      categoryHint: bill.categoryHint,
    );
    final draft = CaptureDraft(
      id: _uuid.v4(),
      type: bill.type,
      amount: bill.amount,
      occurredAt: bill.occurredAt,
      accountId: account.id,
      categoryId: categoryId,
      merchant: bill.merchant,
      note: captureNote(input.sourceType),
      source: captureEntrySource(input.sourceType),
      fingerprint: input.fingerprint,
      rawText: bill.rawText,
      reason: reason,
      status: DraftStatus.pending,
      createdAt: _clock.now(),
    );
    await _repository.saveDraft(draft);
    return draft;
  }
}

Account resolveChannelAccount(List<Account> accounts, String channel) {
  final normalized = channel.trim();
  final aliases = <String, List<String>>{
    '微信': ['wechat', '微信'],
    '支付宝': ['alipay', '支付宝'],
    '云闪付': ['unionpay', '云闪付', '银联'],
  };
  final keys = aliases[normalized] ?? [normalized];
  for (final account in accounts) {
    if (keys.any((key) => account.id == key || account.name.contains(key))) {
      return account;
    }
  }
  return accounts.first;
}

class ConfirmDraft {
  ConfirmDraft(this._repository, this._clock, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final LedgerRepository _repository;
  final Clock _clock;
  final Uuid _uuid;

  Future<Result<LedgerTransaction>> call(CaptureDraft draft) async {
    final current = await _repository.findDraft(draft.id);
    if (current == null || current.status != DraftStatus.pending) {
      return const Failure(AppFailure(FailureCode.notFound, '这条待确认已经处理过了'));
    }
    final posted = await _repository.findByFingerprint(current.fingerprint);
    if (posted.isNotEmpty) {
      await _repository.deleteDraft(current.id);
      final source = current.source == EntrySource.camera ? CaptureSourceType.camera : CaptureSourceType.gallery;
      return Failure(AppFailure(FailureCode.duplicateSuspected, captureDuplicateMessage(source)));
    }
    if (current.amount.fen <= 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
    }
    if (current.type == TransactionType.transfer &&
        (current.counterAccountId == null || current.counterAccountId == current.accountId)) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式'));
    }
    final now = _clock.now();
    final tx = LedgerTransaction(
      id: _uuid.v4(),
      type: current.type,
      amount: current.amount,
      occurredAt: current.occurredAt,
      accountId: current.accountId,
      counterAccountId: current.counterAccountId,
      categoryId: current.categoryId,
      merchant: current.merchant,
      note: current.note,
      source: current.source,
      fingerprint: current.fingerprint,
      createdAt: now,
      updatedAt: now,
    );
    await _repository.postConfirmedDraft(tx, current.id);
    if (current.merchant.trim().isNotEmpty && current.merchant != '未填写商户') {
      await _repository.rememberCategory(current.merchant, current.categoryId);
    }
    await AppLog.info('capture', '确认待入账 ${tx.amount.formatYuan()}');
    return Success(tx);
  }
}

class UpdateDraft {
  UpdateDraft(this._repository);

  final LedgerRepository _repository;

  Future<Result<CaptureDraft>> call(CaptureDraft draft) async {
    final current = await _repository.findDraft(draft.id);
    if (current == null || current.status != DraftStatus.pending) {
      return const Failure(AppFailure(FailureCode.notFound, '这条待确认已经处理过了'));
    }
    if (draft.amount.fen <= 0) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
    }
    if (draft.type == TransactionType.transfer &&
        draft.counterAccountId != null &&
        draft.counterAccountId == draft.accountId) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '转账需要选择不同的转入方式'));
    }
    final accounts = await _repository.listAccounts();
    if (accounts.every((item) => item.id != draft.accountId)) {
      return const Failure(AppFailure(FailureCode.invalidAccount, '请选择支付方式'));
    }
    final categories = await _repository.listCategories();
    final category = categories.where((item) => item.id == draft.categoryId);
    if (category.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '请选择分类'));
    }
    final expected = draft.type == TransactionType.income ? TransactionType.income : TransactionType.expense;
    if (draft.type != TransactionType.transfer && category.first.type != expected) {
      return const Failure(AppFailure(FailureCode.invalidCategory, '分类和收支类型不一致'));
    }
    await _repository.saveDraft(draft);
    return Success(draft);
  }
}

class DiscardDraft {
  DiscardDraft(this._repository);
  final LedgerRepository _repository;

  Future<void> call(String id) async {
    await _repository.deleteDraft(id);
    await AppLog.info('capture', '丢弃待确认账单');
  }
}
