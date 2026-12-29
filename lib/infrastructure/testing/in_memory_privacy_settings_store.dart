import '../../domain/settings/ports/privacy_settings_store.dart';

class InMemoryPrivacySettingsStore implements PrivacySettingsStore {
  InMemoryPrivacySettingsStore([this.hidden = false]);

  bool hidden;

  @override
  Future<bool> loadHidden() async => hidden;

  @override
  Future<void> saveHidden(bool hidden) async {
    this.hidden = hidden;
  }
}
