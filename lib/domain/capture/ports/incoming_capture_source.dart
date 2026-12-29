abstract class IncomingCaptureSource {
  Future<List<String>> takeSharedImagePaths();
  Future<String?> takePasteboardImagePath();
  Future<String?> latestRecentScreenshotPath({Duration maxAge = const Duration(minutes: 15)});
}
