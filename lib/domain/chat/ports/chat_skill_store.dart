abstract class ChatSkillStore {
  Future<Set<String>> loadDisabledIds();

  Future<void> saveDisabledIds(Set<String> ids);
}
