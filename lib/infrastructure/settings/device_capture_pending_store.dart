import 'package:shared_preferences/shared_preferences.dart';

class DeviceCapturePendingStore {
  static const _cameraKey = 'capture_pending_camera_v1';

  Future<void> markCamera() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cameraKey, true);
  }

  Future<bool> takeCamera() async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getBool(_cameraKey) ?? false;
    if (pending) {
      await prefs.remove(_cameraKey);
    }
    return pending;
  }

  Future<void> clearCamera() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cameraKey);
  }
}
