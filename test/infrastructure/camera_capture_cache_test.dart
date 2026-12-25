import 'dart:io';

import 'package:bookkeeping/infrastructure/files/camera_capture_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deletes empty camera cache files and leaves real photos', () async {
    final dir = await Directory.systemTemp.createTemp('camera-cache-test');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final empty = File('${dir.path}/empty.jpg')..writeAsBytesSync(const []);
    final photo = File('${dir.path}/photo.jpg')..writeAsBytesSync(const [1, 2, 3]);
    final other = File('${dir.path}/note.txt')..writeAsStringSync('keep');

    await CameraCaptureCache().deleteEmptyFiles(directory: dir);

    expect(empty.existsSync(), isFalse);
    expect(photo.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);
  });

  test('sweeps abandoned camera jpg leftovers', () async {
    final dir = await Directory.systemTemp.createTemp('camera-cache-sweep');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final photo = File('${dir.path}/leftover.jpg')..writeAsBytesSync(const [9, 9]);
    final nested = Directory('${dir.path}/captures')..createSync();
    final kept = File('${nested.path}/keep.jpg')..writeAsBytesSync(const [1]);

    await CameraCaptureCache().sweepAbandoned(directory: dir);

    expect(photo.existsSync(), isFalse);
    expect(kept.existsSync(), isTrue);
  });

  test('sweeps only abandoned camera picker files', () async {
    final dir = await Directory.systemTemp.createTemp('camera-cache-picker');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final camera = File('${dir.path}/fcf738dc-ca28-491b-bac6-5fb9832b0bee1368724427551121431.jpg')
      ..writeAsBytesSync(const [1, 2, 3]);
    final gallery = File('${dir.path}/photo.jpg')..writeAsBytesSync(const [4, 5]);
    final nested = Directory('${dir.path}/captures')..createSync();
    final kept = File('${nested.path}/keep.jpg')..writeAsBytesSync(const [6]);

    await CameraCaptureCache().sweepAbandonedCameraFiles(directory: dir);

    expect(camera.existsSync(), isFalse);
    expect(gallery.existsSync(), isTrue);
    expect(kept.existsSync(), isTrue);
  });

  test('waits until a camera file has content', () async {
    final dir = await Directory.systemTemp.createTemp('camera-cache-ready');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final file = File('${dir.path}/pending.jpg')..writeAsBytesSync(const []);
    Future<void>.delayed(const Duration(milliseconds: 80), () {
      file.writeAsBytesSync(const [1, 2, 3, 4]);
    });

    final ready = await CameraCaptureCache().waitUntilReady(
      file.path,
      timeout: const Duration(seconds: 1),
      interval: const Duration(milliseconds: 20),
    );

    expect(ready, isTrue);
    expect(file.lengthSync(), 4);
  });

  test('gives up when a camera file stays empty', () async {
    final dir = await Directory.systemTemp.createTemp('camera-cache-empty');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final file = File('${dir.path}/empty-pending.jpg')..writeAsBytesSync(const []);

    final ready = await CameraCaptureCache().waitUntilReady(
      file.path,
      timeout: const Duration(milliseconds: 120),
      interval: const Duration(milliseconds: 20),
    );

    expect(ready, isFalse);
    expect(file.lengthSync(), 0);
  });
}
