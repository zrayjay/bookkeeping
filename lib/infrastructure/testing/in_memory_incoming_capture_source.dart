import '../../domain/capture/ports/incoming_capture_source.dart';

class InMemoryIncomingCaptureSource implements IncomingCaptureSource {
  List<String> shared = [];
  String? pasteboard;
  String? latest;

  @override
  Future<List<String>> takeSharedImagePaths() async {
    final items = List<String>.of(shared);
    shared = [];
    return items;
  }

  @override
  Future<String?> takePasteboardImagePath() async {
    final path = pasteboard;
    pasteboard = null;
    return path;
  }

  @override
  Future<String?> latestRecentScreenshotPath({
    Duration maxAge = const Duration(minutes: 15),
  }) async {
    return latest;
  }
}
