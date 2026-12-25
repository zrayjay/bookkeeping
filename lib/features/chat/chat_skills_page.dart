import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../domain/chat/entities/chat_skill.dart';

class ChatSkillsPage extends ConsumerWidget {
  const ChatSkillsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabledAsync = ref.watch(enabledChatSkillsProvider);
    final loaded = enabledAsync.asData?.value;
    final enabledIds = {
      for (final skill in loaded ?? ChatSkillCatalog.all) skill.id,
    };
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('AI 技能')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const Text(
            '打开后，聊天可以调用对应工具。查询结果仍由本机账本计算。',
            style: TextStyle(color: AppTheme.secondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          for (final skill in ChatSkillCatalog.all)
            _SkillCard(
              skill: skill,
              enabled: enabledIds.contains(skill.id),
              interactive: !enabledAsync.isLoading,
              onChanged: (value) async {
                final store = ref.read(chatSkillStoreProvider);
                final disabled = await store.loadDisabledIds();
                if (value) {
                  disabled.remove(skill.id);
                } else {
                  disabled.add(skill.id);
                }
                await store.saveDisabledIds(disabled);
                ref.read(chatSkillTickProvider.notifier).bump();
              },
            ),
        ],
      ),
    );
  }
}

class _SkillCard extends StatelessWidget {
  const _SkillCard({
    required this.skill,
    required this.enabled,
    required this.interactive,
    required this.onChanged,
  });

  final ChatSkill skill;
  final bool enabled;
  final bool interactive;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(skill.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(skill.description, style: const TextStyle(fontSize: 11, color: AppTheme.muted, height: 1.35)),
                    if (skill.toolNames.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        skill.toolNames.map(ChatSkillCatalog.toolLabel).join(' · '),
                        style: const TextStyle(fontSize: 11, color: AppTheme.secondary),
                      ),
                    ],
                  ],
                ),
              ),
              Switch(
                value: enabled,
                onChanged: interactive ? onChanged : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
