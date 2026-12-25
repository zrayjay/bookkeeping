import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/chat/ports/chat_skill_store.dart';

class DeviceChatSkillStore implements ChatSkillStore {
  static const _key = 'chat_skill_disabled';

  @override
  Future<Set<String>> loadDisabledIds() async {
    final prefs = await SharedPreferences.getInstance();
    return {...?prefs.getStringList(_key)};
  }

  @override
  Future<void> saveDisabledIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, ids.toList()..sort());
  }
}
