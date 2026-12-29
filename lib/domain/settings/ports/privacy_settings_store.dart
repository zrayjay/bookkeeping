abstract class PrivacySettingsStore {
  Future<bool> loadHidden();

  Future<void> saveHidden(bool hidden);
}
