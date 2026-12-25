import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../core/error/app_failure.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../core/time/clock.dart';
import '../../domain/capture/capture_copy.dart';
import '../../domain/capture/entities/capture_input.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../infrastructure/files/camera_capture_cache.dart';
import '../capture/capture_batch.dart';
import '../capture/capture_commands.dart';

class ChatImageRecorder {
  ChatImageRecorder({
    required IngestCapture ingestCapture,
    required IngestCaptureBatch ingestCaptureBatch,
    required Clock clock,
    CameraCaptureCache? cameraCache,
  })  : _ingestCapture = ingestCapture,
        _ingestCaptureBatch = ingestCaptureBatch,
        _clock = clock,
        _cameraCache = cameraCache ?? CameraCaptureCache();

  final IngestCapture _ingestCapture;
  final IngestCaptureBatch _ingestCaptureBatch;
  final Clock _clock;
  final CameraCaptureCache _cameraCache;

  Future<Result<ChatTurn>> record({
    required List<String> imagePaths,
    required String note,
    required CaptureSourceType imageSource,
  }) {
    if (imagePaths.length == 1) {
      return _recordOne(imagePaths.first, note, imageSource);
    }
    return _recordMany(imagePaths, note, imageSource);
  }

  Future<Result<ChatTurn>> _recordMany(
    List<String> imagePaths,
    String note,
    CaptureSourceType imageSource,
  ) async {
    try {
      final skipped = imagePaths.length > CaptureBatchSummary.maxBatchSize
          ? imagePaths.length - CaptureBatchSummary.maxBatchSize
          : 0;
      final selected = imagePaths.take(CaptureBatchSummary.maxBatchSize).toList();
      final inputs = <CaptureInput>[];
      var unreadable = 0;
      for (final path in selected) {
        try {
          if (imageSource == CaptureSourceType.camera) {
            await _cameraCache.waitUntilReady(path);
          }
          final bytes = await File(path).readAsBytes();
          if (bytes.isEmpty) {
            unreadable += 1;
            continue;
          }
          inputs.add(
            CaptureInput(
              sourceType: imageSource,
              imagePath: path,
              capturedAt: _clock.now(),
              fingerprint: sha256.convert(bytes).toString(),
            ),
          );
        } catch (_) {
          unreadable += 1;
        }
      }
      if (inputs.isEmpty) {
        return Failure(
          AppFailure(
            FailureCode.captureFailed,
            captureReadFailureMessage(imageSource),
          ),
        );
      }
      final summary = await _ingestCaptureBatch.call(
        inputs,
        unreadable: unreadable,
        skipped: skipped,
        camera: imageSource == CaptureSourceType.camera,
      );
      final prefix = note.isEmpty ? '' : '已结合说明处理。';
      return Success(
        ChatTurn(
          reply: '$prefix${summary.message}',
          recorded: summary.singlePosted,
          draft: summary.singleDraft,
          usedTools: const ['image_record'],
          mutatedLedger: summary.posted > 0 || summary.drafted > 0,
          recordAction: summary.posted > 0 ? ChatRecordAction.created : null,
        ),
      );
    } catch (error, stack) {
      await AppLog.error('chat', '聊天多图识别失败', error: error, stackTrace: stack);
      return Failure(AppFailure(FailureCode.captureFailed, '图片读取失败：$error'));
    }
  }

  Future<Result<ChatTurn>> _recordOne(
    String imagePath,
    String note,
    CaptureSourceType imageSource,
  ) async {
    try {
      if (imageSource == CaptureSourceType.camera) {
        await _cameraCache.waitUntilReady(imagePath);
      }
      final bytes = await File(imagePath).readAsBytes();
      if (bytes.isEmpty) {
        return Failure(
          AppFailure(
            FailureCode.captureFailed,
            captureReadFailureMessage(imageSource),
          ),
        );
      }
      final fingerprint = sha256.convert(bytes).toString();
      final result = await _ingestCapture.call(
        CaptureInput(
          sourceType: imageSource,
          imagePath: imagePath,
          capturedAt: _clock.now(),
          fingerprint: fingerprint,
        ),
      );
      return result.fold((value) {
        if (value.transaction != null) {
          final tx = value.transaction!;
          final prefix = note.isEmpty ? '已根据图片记入' : '已根据图片和说明记入';
          return Success(
            ChatTurn(
              reply: '$prefix ${tx.amount.formatYuan()} · ${tx.merchant}',
              recorded: tx,
              usedTools: const ['image_record'],
              mutatedLedger: true,
              recordAction: ChatRecordAction.created,
            ),
          );
        }
        final draft = value.draft!;
        return Success(
          ChatTurn(
            reply: '图片已识别，但需要确认：${draft.reason}',
            draft: draft,
            usedTools: const ['image_record'],
            mutatedLedger: true,
          ),
        );
      }, (failure) => Failure(failure));
    } catch (error, stack) {
      await AppLog.error('chat', '聊天图片识别失败', error: error, stackTrace: stack);
      final prefix = imageSource == CaptureSourceType.camera
          ? '照片读取失败'
          : '图片读取失败';
      return Failure(AppFailure(FailureCode.captureFailed, '$prefix：$error'));
    }
  }
}
