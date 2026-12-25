import 'package:flutter/services.dart';

String cameraPickErrorMessage(Object error, {bool gallery = false}) {
  if (error is PlatformException) {
    switch (error.code) {
      case 'camera_access_denied':
      case 'camera_access_restricted':
        return '需要相机权限才能拍照识别';
      case 'photo_access_denied':
      case 'photo_access_restricted':
        return '需要相册权限才能选择截图';
      case 'no_available_camera':
        return '这台设备没有可用相机';
      case 'already_active':
        return '正在打开相机，请稍后再试';
    }
  }
  return gallery ? '图片读取失败，请再试一次' : '拍照失败，请再试一次';
}
