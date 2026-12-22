import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../domain/capture/entities/capture_draft.dart';

class InboxPage extends ConsumerWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts = ref.watch(draftsProvider);
    return drafts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('待确认加载失败：$error')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(child: Text('没有待确认的记录'));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          itemCount: items.length,
          itemBuilder: (context, index) => _DraftCard(draft: items[index]),
        );
      },
    );
  }
}

class _DraftCard extends ConsumerWidget {
  const _DraftCard({required this.draft});

  final CaptureDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(draft.merchant, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(draft.amount.formatYuan(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(draft.reason),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await ref.read(discardDraftProvider).call(draft.id);
                      ref.read(ledgerTickProvider.notifier).bump();
                    },
                    child: const Text('丢弃'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      await ref.read(confirmDraftProvider).call(draft);
                      ref.read(ledgerTickProvider.notifier).bump();
                    },
                    child: const Text('确认入账'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
