import '../../domain/chat/ports/chat_skill_store.dart';

class InMemoryChatSkillStore implements ChatSkillStore {
  InMemoryChatSkillStore([Set<String>? disabledIds]) : _disabledIds = {...?disabledIds};

  Set<String> _disabledIds;

  @override
  Future<Set<String>> loadDisabledIds() async => {..._disabledIds};

  @override
  Future<void> saveDisabledIds(Set<String> ids) async {
    _disabledIds = {...ids};
  }
}
