abstract class CaptureFileStore {
  Future<String> persistTempCopy(String sourcePath);
  Future<void> deleteIfExists(String path);
}
