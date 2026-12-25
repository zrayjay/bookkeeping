import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// 选图时压成 JPEG，避免 iPhone 相册里的 HEIC 无法识别。
const captureImageQuality = 92;

const _imageChannel = MethodChannel('bookkeeping/image');

/// 模拟器等没有相机的设备上，系统选图插件会弹出英文提示。先问原生层能不能用相机。
Future<bool> captureCameraAvailable({MethodChannel? channel}) async {
  try {
    final available = await (channel ?? _imageChannel).invokeMethod<bool>('isCameraAvailable');
    return available ?? true;
  } catch (_) {
    return true;
  }
}

Future<List<XFile>> pickCaptureScreenshots(
  ImagePicker picker, {
  required int limit,
}) {
  return picker.pickMultiImage(
    limit: limit,
    imageQuality: captureImageQuality,
  );
}

Future<XFile?> pickCapturePhoto(
  ImagePicker picker, {
  MethodChannel? channel,
}) async {
  if (!await captureCameraAvailable(channel: channel)) {
    throw PlatformException(
      code: 'no_available_camera',
      message: '这台设备没有可用相机',
    );
  }
  return picker.pickImage(
    source: ImageSource.camera,
    preferredCameraDevice: CameraDevice.rear,
    imageQuality: captureImageQuality,
  );
}
