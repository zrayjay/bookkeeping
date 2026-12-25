import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/widgets/empty/app_empty.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/skeleton_loading.dart';
import '../../domain/chat/entities/chat_faq.dart';

class ChatFaqsPage extends ConsumerStatefulWidget {
  const ChatFaqsPage({super.key});

  @override
  ConsumerState<ChatFaqsPage> createState() => _ChatFaqsPageState();
}

class _ChatFaqsPageState extends ConsumerState<ChatFaqsPage> {
  List<ChatFaq>? _draftOrder;

  List<ChatFaq> _visible(List<ChatFaq> faqs) {
    final draft = _draftOrder;
    if (draft == null || draft.length != faqs.length) return faqs;
    final ids = faqs.map((item) => item.id).toSet();
    if (draft.any((item) => !ids.contains(item.id))) return faqs;
    return draft;
  }

  Future<void> _add() async {
    final saved = await _edit();
    if (saved && mounted) {
      ref.read(chatFaqTickProvider.notifier).bump();
    }
  }

  Future<void> _openActions(ChatFaq faq) async {
    final action = await showAppActionSheet<String>(
      context: context,
      title: faq.text,
      items: const [
        AppActionSheetItem(value: 'edit', label: '修改', icon: Icons.edit_rounded),
        AppActionSheetItem(value: 'delete', label: '删除', icon: Icons.delete_outline_rounded, destructive: true),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        final saved = await _edit(faq);
        if (saved && mounted) {
          ref.read(chatFaqTickProvider.notifier).bump();
        }
      case 'delete':
        await showAppConfirmDialog(
          context: context,
          title: '删除这条常见问题？',
          message: '删除后，聊天输入框上方将不再显示它。',
          confirmLabel: '删除',
          destructive: true,
          onConfirm: () async {
            final result = await ref.read(deleteChatFaqProvider).call(faq.id);
            if (result.isFailure) {
              throw result.failure;
            }
            ref.read(chatFaqTickProvider.notifier).bump();
          },
        );
    }
  }

  Future<bool> _edit([ChatFaq? faq]) async {
    final saved = await showAppBottomSheet<bool>(
      context: context,
      builder: (_) => _FaqEditor(faq: faq),
    );
    return saved == true;
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final faqs = ref.read(chatFaqsProvider).asData?.value;
    if (faqs == null) return;
    final items = List<ChatFaq>.of(_visible(faqs));
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;
    final moved = items.removeAt(oldIndex);
    items.insert(newIndex, moved);
    setState(() => _draftOrder = items);
    final result = await ref.read(reorderChatFaqsProvider).call(items.map((item) => item.id).toList());
    if (!mounted) return;
    if (result.isFailure) {
      setState(() => _draftOrder = null);
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(chatFaqTickProvider.notifier).bump();
    setState(() => _draftOrder = null);
  }

  Future<void> _reset() async {
    await showAppConfirmDialog(
      context: context,
      title: '恢复默认常见问题？',
      message: '当前列表会被默认问题替换。',
      confirmLabel: '恢复',
      onConfirm: () async {
        await ref.read(resetChatFaqsProvider).call();
        ref.read(chatFaqTickProvider.notifier).bump();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final faqsAsync = ref.watch(chatFaqsProvider);
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('常见问题'),
        actions: [
          IconButton(
            tooltip: '恢复默认',
            onPressed: _reset,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
          IconButton(
            tooltip: '新增问题',
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _buildBody(faqsAsync),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: AppButton(
            label: '新增问题',
            filled: true,
            expand: true,
            icon: Icons.add_rounded,
            onPressed: _add,
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AsyncValue<List<ChatFaq>> faqsAsync) {
    if (faqsAsync.hasError && !faqsAsync.hasValue) {
      return AppError(
        message: '${faqsAsync.error}',
        onRetry: () => ref.invalidate(chatFaqsProvider),
      );
    }
    if (!faqsAsync.hasValue) {
      return const SkeletonList();
    }
    final faqs = _visible(faqsAsync.requireValue);
    if (faqs.isEmpty) {
      return const AppEmpty(
        icon: Icons.help_outline_rounded,
        title: '还没有常见问题',
        message: '添加后，聊天输入框上方会出现可点击的快捷提问。',
      );
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      buildDefaultDragHandles: false,
      itemCount: faqs.length,
      onReorder: _reorder,
      proxyDecorator: (child, index, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final t = Curves.easeOut.transform(animation.value);
            return Material(
              color: Colors.transparent,
              elevation: 8 * t,
              shadowColor: const Color(0x33101828),
              borderRadius: BorderRadius.circular(20),
              child: child,
            );
          },
          child: child,
        );
      },
      itemBuilder: (context, index) {
        final faq = faqs[index];
        return Padding(
          key: ValueKey(faq.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(faq.text, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        const Text('长按拖动可调整顺序', style: TextStyle(fontSize: 11, color: AppTheme.muted)),
                      ],
                    ),
                  ),
                  ReorderableDelayedDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Icon(Icons.drag_indicator_rounded, color: AppTheme.muted),
                    ),
                  ),
                  IconButton(
                    tooltip: '更多',
                    onPressed: () => _openActions(faq),
                    icon: const Icon(Icons.more_horiz_rounded),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FaqEditor extends ConsumerStatefulWidget {
  const _FaqEditor({this.faq});

  final ChatFaq? faq;

  @override
  ConsumerState<_FaqEditor> createState() => _FaqEditorState();
}

class _FaqEditorState extends ConsumerState<_FaqEditor> {
  late final TextEditingController _text;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.faq?.text ?? '');
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(saveChatFaqProvider).call(
          id: widget.faq?.id,
          text: _text.text,
        );
    if (!mounted) return;
    if (result.isFailure) {
      setState(() {
        _saving = false;
        _error = result.failure.message;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.faq != null;
    return AppSheetScaffold(
      title: editing ? '修改常见问题' : '新增常见问题',
      footer: SizedBox(
        width: double.infinity,
        child: AppButton(
          label: editing ? '保存' : '添加',
          filled: true,
          expand: true,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            autofocus: true,
            maxLength: ChatFaq.maxLength,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: '问题内容',
              hintText: '例如：这个月餐饮花了多少',
              counterText: '',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppTheme.expense)),
          ],
        ],
      ),
    );
  }
}
