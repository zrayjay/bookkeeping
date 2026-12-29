import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/money/privacy_money.dart';
import '../../../core/widgets/empty/app_empty.dart';
import '../../../core/widgets/loading/inline_loading.dart';
import '../../../domain/chat/entities/chat_message.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../assistant_avatar.dart';
import 'chat_result_cards.dart';

class ChatBubble extends ConsumerWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.onOpenInbox,
    this.onConfirm,
    this.onCancel,
  });

  final ChatMessage message;
  final VoidCallback onOpenInbox;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = message.isUser;
    final hideAmounts = ref.watch(privacyHiddenProvider);
    final bubble = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * (mine ? 0.82 : 0.72),
      ),
      decoration: BoxDecoration(
        color: mine ? AppTheme.primary : AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.allImagePaths.isNotEmpty) ...[
            _ChatImages(paths: message.allImagePaths, mine: mine),
            const SizedBox(height: 8),
          ],
          Text(
            privacyText(message.content, hidden: hideAmounts),
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: mine ? Colors.white : AppTheme.ink,
            ),
          ),
          if (message.turn?.usedTools.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tool in message.turn!.usedTools)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      ChatSkillCatalog.toolLabel(tool),
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (message.turn?.query != null) ...[
            const SizedBox(height: 10),
            ChatQueryCard(result: message.turn!.query!),
          ],
          if (message.turn?.assets != null) ...[
            const SizedBox(height: 10),
            ChatAssetCard(result: message.turn!.assets!),
          ],
          if (message.turn?.budget != null) ...[
            const SizedBox(height: 10),
            ChatBudgetCard(result: message.turn!.budget!),
          ],
          if (message.turn?.compare != null) ...[
            const SizedBox(height: 10),
            ChatCompareCard(result: message.turn!.compare!),
          ],
          if (message.turn?.analysis != null) ...[
            const SizedBox(height: 10),
            ChatAnalysisCard(result: message.turn!.analysis!),
          ],
          if (message.turn?.annualBill != null) ...[
            const SizedBox(height: 10),
            ChatAnnualBillCard(result: message.turn!.annualBill!),
          ],
          if (message.turn?.pending != null) ...[
            const SizedBox(height: 10),
            ChatPendingCard(
              action: message.turn!.pending!,
              onConfirm: onConfirm,
              onCancel: onCancel,
            ),
          ],
          if (message.turn?.recorded != null) ...[
            const SizedBox(height: 10),
            ChatRecordCard(
              transactionLabel: recordLabel(message.turn!, hidden: hideAmounts),
            ),
          ],
          if (message.turn?.draft != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onOpenInbox, child: const Text('去待确认处理')),
          ],
        ],
      ),
    );
    if (mine) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2, right: 8),
            child: AssistantAvatar(size: 32),
          ),
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({
    super.key,
    required this.skills,
    required this.assistantName,
    required this.bottomInset,
  });

  final List<ChatSkill> skills;
  final String assistantName;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(24, 36, 24, bottomInset + 28),
      children: [
        AppEmpty(
          icon: Icons.chat_bubble_outline_rounded,
          leading: const AssistantAvatar(size: 56),
          title: assistantName,
          message: '可以查收支、看分析和年度账单，也可以发文字或图片让我帮你记账。',
        ),
        if (skills.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            '已启用技能',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final skill in skills)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    skill.name,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.secondary,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class ChatTypingBubble extends StatelessWidget {
  const ChatTypingBubble({super.key});

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 2, right: 8),
            child: AssistantAvatar(size: 32),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.all(Radius.circular(18)),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: InlineLoading(size: InlineLoadingSize.small),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatImages extends StatelessWidget {
  const _ChatImages({required this.paths, required this.mine});

  final List<String> paths;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    if (paths.length == 1) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: mine ? const Color(0x332F6BFF) : AppTheme.canvas,
          child: Image.file(
            File(paths.first),
            width: double.infinity,
            height: 220,
            cacheWidth: 720,
            cacheHeight: 440,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox(
              height: 120,
              child: Center(child: Text('图片已失效')),
            ),
          ),
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final path in paths)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(path),
              width: 72,
              height: 72,
              cacheWidth: 144,
              cacheHeight: 144,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox(
                width: 72,
                height: 72,
                child: Center(child: Text('失效')),
              ),
            ),
          ),
      ],
    );
  }
}

String recordLabel(ChatTurn turn, {bool hidden = false}) {
  final tx = turn.recorded!;
  final action = switch (turn.recordAction) {
    ChatRecordAction.updated => '已修改',
    ChatRecordAction.deleted => '已删除',
    _ => tx.type.label,
  };
  return '$action ${privacyYuan(tx.amount, hidden: hidden, withSymbol: true)} · ${tx.merchant}';
}
