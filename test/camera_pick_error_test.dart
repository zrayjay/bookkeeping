import 'package:bookkeeping/app/camera_pick_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps camera permission and missing camera errors', () {
    expect(
      cameraPickErrorMessage(PlatformException(code: 'camera_access_denied')),
      '需要相机权限才能拍照识别',
    );
    expect(
      cameraPickErrorMessage(PlatformException(code: 'no_available_camera')),
      '这台设备没有可用相机',
    );
    expect(
      cameraPickErrorMessage(PlatformException(code: 'already_active')),
      '正在打开相机，请稍后再试',
    );
    expect(
      cameraPickErrorMessage(PlatformException(code: 'photo_access_denied')),
      '需要相册权限才能选择截图',
    );
    expect(
      cameraPickErrorMessage(PlatformException(code: 'photo_access_restricted')),
      '需要相册权限才能选择截图',
    );
    expect(
      cameraPickErrorMessage(PlatformException(code: 'camera_access_restricted')),
      '需要相机权限才能拍照识别',
    );
    expect(cameraPickErrorMessage(Exception('boom')), '拍照失败，请再试一次');
    expect(
      cameraPickErrorMessage(Exception('boom'), gallery: true),
      '图片读取失败，请再试一次',
    );
  });
}
