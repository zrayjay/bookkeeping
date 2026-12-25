import '../../../domain/chat/entities/chat_skill.dart';
import 'chat_skill_plugin.dart';

class ImageRecordSkill implements ChatSkillPlugin {
  @override
  ChatSkill get skill => ChatSkillCatalog.imageRecord;

  @override
  List<ChatToolPlugin> get tools => const [];
}
