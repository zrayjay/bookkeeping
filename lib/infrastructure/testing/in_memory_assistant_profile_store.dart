import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/ports/assistant_profile_store.dart';

class InMemoryAssistantProfileStore implements AssistantProfileStore {
  InMemoryAssistantProfileStore([AssistantProfile? profile])
      : _profile = profile ?? AssistantProfile.defaults;

  AssistantProfile _profile;

  @override
  Future<AssistantProfile> load() async => _profile;

  @override
  Future<void> save(AssistantProfile profile) async {
    _profile = profile;
  }
}
