import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/ports/assistant_profile_store.dart';

class DeviceAssistantProfileStore implements AssistantProfileStore {
  static const _key = 'assistant_profile_v1';

  @override
  Future<AssistantProfile> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key)?.trim() ?? '';
    if (raw.isEmpty) return AssistantProfile.defaults;
    return AssistantProfile(name: raw);
  }

  @override
  Future<void> save(AssistantProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, profile.name.trim());
  }
}
