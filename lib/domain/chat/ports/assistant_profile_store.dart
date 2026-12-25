import '../entities/assistant_profile.dart';

abstract class AssistantProfileStore {
  Future<AssistantProfile> load();

  Future<void> save(AssistantProfile profile);
}
