import 'package:image_picker/image_picker.dart';

import '../../application/capture/capture_batch.dart';
import '../../app/camera_pick_error.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../infrastructure/files/camera_capture_cache.dart';

class ChatImagePickResult {
  const ChatImagePickResult({
    required this.paths,
    required this.source,
    this.error,
    this.skipped = 0,
  });

  final List<String> paths;
  final CaptureSourceType source;
  final String? error;
  final int skipped;
}

class ChatImageAttach {
  ChatImageAttach({
    ImagePicker? picker,
    CameraCaptureCache? cameraCache,
  })  : _picker = picker ?? ImagePicker(),
        _cameraCache = cameraCache ?? CameraCaptureCache();

  final ImagePicker _picker;
  final CameraCaptureCache _cameraCache;

  CameraCaptureCache get cameraCache => _cameraCache;

  Future<ChatImagePickResult?> pick(ImageSource source) async {
    try {
      final picked = <String>[];
      if (source == ImageSource.gallery) {
        final files = await _picker.pickMultiImage(
          limit: CaptureBatchSummary.maxBatchSize,
        );
        if (files.isEmpty) return null;
        picked.addAll(files.map((file) => file.path));
      } else {
        final file = await _picker.pickImage(
          source: source,
          preferredCameraDevice: CameraDevice.rear,
        );
        if (file == null) {
          await _cameraCache.deleteEmptyFiles();
          return null;
        }
        final ready = await _cameraCache.waitUntilReady(file.path);
        if (!ready) {
          await _cameraCache.deleteIfExists(file.path);
          await _cameraCache.deleteEmptyFiles();
          return const ChatImagePickResult(
            paths: [],
            source: CaptureSourceType.camera,
            error: '照片读取失败',
          );
        }
        picked.add(file.path);
      }
      final skipped = picked.length > CaptureBatchSummary.maxBatchSize
          ? picked.length - CaptureBatchSummary.maxBatchSize
          : 0;
      return ChatImagePickResult(
        paths: picked.take(CaptureBatchSummary.maxBatchSize).toList(),
        source: source == ImageSource.camera
            ? CaptureSourceType.camera
            : CaptureSourceType.gallery,
        skipped: skipped,
      );
    } catch (error) {
      if (source == ImageSource.camera) {
        await _cameraCache.deleteEmptyFiles();
      }
      return ChatImagePickResult(
        paths: const [],
        source: source == ImageSource.camera
            ? CaptureSourceType.camera
            : CaptureSourceType.gallery,
        error: source == ImageSource.camera
            ? cameraPickErrorMessage(error)
            : '图片读取失败，请再试一次',
      );
    }
  }
}
