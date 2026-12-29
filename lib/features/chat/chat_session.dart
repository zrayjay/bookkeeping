import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import '../../application/capture/capture_batch.dart';
import '../../application/chat/chat_commands.dart';
import '../../domain/chat/entities/chat_message.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/chat/ports/chat_history_store.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../infrastructure/files/camera_capture_cache.dart';
import 'chat_image_attach.dart';

class ChatTick extends ChangeNotifier {
  void ping() => notifyListeners();
}

class ChatSession {
  ChatSession({
    required ChatHistoryStore historyStore,
    required ChatWithLedger chat,
    ChatImageAttach? images,
    required VoidCallback onLedgerMutated,
    required VoidCallback onSettingsMutated,
    Future<void> Function(ChatExportResult export)? onExport,
  })  : _historyStore = historyStore,
        _chat = chat,
        _images = images ?? ChatImageAttach(),
        _onLedgerMutated = onLedgerMutated,
        _onSettingsMutated = onSettingsMutated,
        _onExport = onExport;

  final ChatHistoryStore _historyStore;
  final ChatWithLedger _chat;
  final ChatImageAttach _images;
  final VoidCallback _onLedgerMutated;
  final VoidCallback _onSettingsMutated;
  final Future<void> Function(ChatExportResult export)? _onExport;
  final transcriptTick = ChatTick();
  final composerTick = ChatTick();

  final messages = <ChatMessage>[];
  final imagePaths = <String>[];
  final _sessionCameraPaths = <String>{};

  TextEditingController? _input;
  CaptureSourceType imageSource = CaptureSourceType.gallery;
  bool sending = false;
  bool loadingHistory = true;
  bool attachOpen = false;
  String? error;
  var _disposed = false;

  void bindInput(TextEditingController input) {
    _input = input;
  }

  Future<void> loadHistory() async {
    final stored = await _historyStore.load();
    if (_disposed) return;
    messages
      ..clear()
      ..addAll(stored);
    loadingHistory = false;
    _pingTranscript();
  }

  Future<void> persistHistory() async {
    _stripHistoryImages();
    final snapshotLength = messages.length;
    await _historyStore.save(List.of(messages));
    final stored = await _historyStore.load();
    if (_disposed || messages.length != snapshotLength) return;
    messages
      ..clear()
      ..addAll(stored);
    _pingTranscript();
  }

  Future<bool> clearHistory() async {
    if (sending || messages.isEmpty) return false;
    await _historyStore.clear();
    if (_disposed) return false;
    final cameraPaths = {..._sessionCameraPaths};
    messages.clear();
    error = null;
    _sessionCameraPaths.clear();
    _pingTranscript();
    _pingComposer();
    for (final path in cameraPaths) {
      await _images.cameraCache.deleteIfExists(path);
    }
    return true;
  }

  void toggleAttach() {
    if (sending) return;
    attachOpen = !attachOpen;
    _pingComposer();
  }

  void closeAttach() {
    if (!attachOpen) return;
    attachOpen = false;
    _pingComposer();
  }

  Future<void> pickImage(ImageSource source) async {
    if (sending) return;
    attachOpen = false;
    _pingComposer();
    final picked = await _images.pick(source);
    if (picked == null || _disposed) return;
    if (picked.error != null) {
      error = picked.error;
      _pingComposer();
      return;
    }
    final previousPaths = [...imagePaths];
    final previousSource = imageSource;
    imagePaths
      ..clear()
      ..addAll(picked.paths);
    imageSource = picked.source;
    if (picked.source == CaptureSourceType.camera) {
      _sessionCameraPaths.addAll(picked.paths);
    }
    error = picked.skipped > 0
        ? '一次最多识别 ${CaptureBatchSummary.maxBatchSize} 张，已跳过其余 ${picked.skipped} 张'
        : null;
    _pingComposer();
    for (final path in previousPaths) {
      if (!picked.paths.contains(path)) {
        unawaited(_deleteCameraCache(path, previousSource));
      }
    }
  }

  void removeImage(int index) {
    if (index < 0 || index >= imagePaths.length) return;
    final path = imagePaths[index];
    final source = imageSource;
    imagePaths.removeAt(index);
    if (imagePaths.isEmpty) {
      imageSource = CaptureSourceType.gallery;
    }
    _pingComposer();
    unawaited(_deleteCameraCache(path, source));
  }

  Future<void> send({String? preset}) async {
    final input = _input;
    final text = (preset ?? input?.text ?? '').trim();
    final paths = preset == null ? [...imagePaths] : const <String>[];
    if ((text.isEmpty && paths.isEmpty) || sending) return;
    final fromPreset = preset != null;
    final previousInput = input?.text ?? '';
    final previousImages = [...imagePaths];
    final previousSource = imageSource;
    final source = imageSource;
    sending = true;
    attachOpen = false;
    error = null;
    messages.add(
      ChatMessage(
        role: ChatRole.user,
        content: text.isEmpty
            ? (paths.length > 1 ? '请识别这些图片并记账' : '请识别这张图片并记账')
            : text,
        imagePath: paths.isEmpty ? null : paths.first,
        imagePaths: paths,
      ),
    );
    if (!fromPreset) {
      input?.clear();
      imagePaths.clear();
      imageSource = CaptureSourceType.gallery;
    }
    _pingTranscript();
    _pingComposer();

    final result = await _chat.call(
      history: messages.sublist(0, messages.length - 1),
      question: text,
      imagePath: paths.isEmpty ? null : paths.first,
      imagePaths: paths,
      imageSource: source,
    );
    if (_disposed) return;
    ChatExportResult? export;
    result.fold(
      (turn) {
        if (turn.mutatedLedger || turn.recorded != null || turn.draft != null) {
          _onLedgerMutated();
        }
        if (turn.mutatedSettings) {
          _onSettingsMutated();
        }
        export = turn.export;
        messages.add(
          ChatMessage(
            role: ChatRole.assistant,
            content: turn.reply,
            turn: turn,
          ),
        );
      },
      (failure) {
        if (messages.isNotEmpty && messages.last.isUser) {
          messages.removeLast();
        }
        if (fromPreset) {
          _restoreComposer(previousInput, previousImages, previousSource);
        } else {
          _restoreComposer(text, paths, source);
        }
        error = failure.message;
      },
    );
    await persistHistory();
    if (_disposed) return;
    sending = false;
    _pingTranscript();
    _pingComposer();
    final exported = export;
    if (exported != null) {
      await _onExport?.call(exported);
    }
  }

  Future<void> confirmPending(int index) async {
    if (index < 0 || index >= messages.length) return;
    final pending = messages[index].turn?.pending;
    if (pending == null || sending) return;
    sending = true;
    error = null;
    _pingTranscript();
    _pingComposer();
    final result = await _chat.confirmPending(pending);
    if (_disposed) return;
    result.fold(
      (turn) {
        if (turn.mutatedLedger) {
          _onLedgerMutated();
        }
        if (turn.mutatedSettings) {
          _onSettingsMutated();
        }
        messages[index] = messages[index].copyWith(
          turn: messages[index].turn!.copyWith(clearPending: true),
        );
        messages.add(
          ChatMessage(
            role: ChatRole.assistant,
            content: turn.reply,
            turn: turn,
          ),
        );
      },
      (failure) {
        error = failure.message;
      },
    );
    await persistHistory();
    if (_disposed) return;
    sending = false;
    _pingTranscript();
    _pingComposer();
  }

  Future<void> cancelPending(int index) async {
    if (index < 0 || index >= messages.length) return;
    final pending = messages[index].turn?.pending;
    if (pending == null || sending) return;
    final turn = _chat.cancelPending(pending);
    messages[index] = messages[index].copyWith(
      turn: messages[index].turn!.copyWith(clearPending: true),
    );
    messages.add(
      ChatMessage(role: ChatRole.assistant, content: turn.reply, turn: turn),
    );
    _pingTranscript();
    await persistHistory();
  }

  void _restoreComposer(
    String text,
    List<String> images,
    CaptureSourceType source,
  ) {
    final input = _input;
    if (input != null) {
      input.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    imagePaths
      ..clear()
      ..addAll(images);
    imageSource = source;
  }

  void _stripHistoryImages() {
    for (var i = 0; i < messages.length; i++) {
      final paths = messages[i].allImagePaths;
      if (paths.isEmpty) continue;
      messages[i] = messages[i].copyWith(clearImage: true);
      for (final path in paths) {
        final cameraFile =
            _sessionCameraPaths.remove(path) ||
            CameraCaptureCache.isCameraCaptureFile(path);
        if (cameraFile) {
          unawaited(_images.cameraCache.deleteIfExists(path));
        }
      }
    }
  }

  Future<void> _deleteCameraCache(String? path, CaptureSourceType source) async {
    if (source != CaptureSourceType.camera || path == null) return;
    _sessionCameraPaths.remove(path);
    await _images.cameraCache.deleteIfExists(path);
  }

  void _pingTranscript() {
    if (!_disposed) transcriptTick.ping();
  }

  void _pingComposer() {
    if (!_disposed) composerTick.ping();
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final path in imagePaths) {
      await _deleteCameraCache(path, imageSource);
    }
    transcriptTick.dispose();
    composerTick.dispose();
  }
}
