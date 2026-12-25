import 'package:bookkeeping/infrastructure/settings/device_capture_pending_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('camera pending flag is consumed once after a lost capture', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DeviceCapturePendingStore();

    expect(await store.takeCamera(), isFalse);
    await store.markCamera();
    expect(await store.takeCamera(), isTrue);
    expect(await store.takeCamera(), isFalse);
  });
}
