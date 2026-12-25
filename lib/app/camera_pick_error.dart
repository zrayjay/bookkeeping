import 'package:flutter/services.dart';

String cameraPickErrorMessage(Object error) {
  if (error is PlatformException) {
    switch (error.code) {
      case 'camera_access_denied':
        return '需要相机权限才能拍照识别';
      case 'no_available_camera':
        return '这台设备没有可用相机';
      case 'already_active':
        return '正在打开相机，请稍后再试';
    }
  }
  return '拍照失败，请再试一次';
}
