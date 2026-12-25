import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class ChatSkillRegistry {
  ChatSkillRegistry(this.plugins);

  final List<ChatSkillPlugin> plugins;

  List<ChatSkill> get skills => [for (final plugin in plugins) plugin.skill];

  Set<String> enabledIds(Set<String> disabledIds) {
    return {
      for (final skill in skills)
        if (!disabledIds.contains(skill.id)) skill.id,
    };
  }

  List<ChatToolSpec> toolsFor(Set<String> enabledIds) {
    return [
      for (final plugin in plugins)
        if (enabledIds.contains(plugin.skill.id))
          for (final tool in plugin.tools) tool.spec,
    ];
  }

  ChatToolPlugin? findTool(String name) {
    for (final plugin in plugins) {
      for (final tool in plugin.tools) {
        if (tool.spec.name == name) return tool;
      }
    }
    return null;
  }

  String? skillIdForTool(String name) => findTool(name)?.spec.skillId;

  Future<ChatToolOutcome> execute({
    required ChatToolCall call,
    required Set<String> enabledIds,
  }) async {
    final tool = findTool(call.name);
    if (tool == null) {
      return ChatToolOutcome(content: '没有名为 ${call.name} 的工具。');
    }
    if (!enabledIds.contains(tool.spec.skillId)) {
      return ChatToolOutcome(content: '技能已关闭，不能调用 ${tool.spec.label}。');
    }
    try {
      return await tool.execute(ChatToolArgs.parse(call.arguments).raw);
    } catch (error) {
      return ChatToolOutcome(content: '工具执行失败：$error');
    }
  }
}
