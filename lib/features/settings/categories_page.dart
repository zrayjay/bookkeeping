import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/category_visuals.dart';
import '../../app/widgets/app_overlays.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/skeleton_loading.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';

class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});

  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  TransactionType _type = TransactionType.expense;

  Future<void> _add() async {
    final created = await showCategoryEditor(context: context, type: _type);
    if (created != null && mounted) {
      ref.read(ledgerTickProvider.notifier).bump();
    }
  }

  List<Category>? _draftOrder;

  List<Category> _visibleCategories(List<Category> all) {
    final sameType = all.where((item) => item.type == _type).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final draft = _draftOrder;
    if (draft == null || draft.length != sameType.length || draft.any((item) => item.type != _type)) {
      return sameType;
    }
    final ids = sameType.map((item) => item.id).toSet();
    if (draft.any((item) => !ids.contains(item.id))) {
      return sameType;
    }
    return draft;
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final categories = ref.read(categoriesProvider).asData?.value;
    if (categories == null) return;
    final items = List<Category>.of(_visibleCategories(categories));
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;
    final moved = items.removeAt(oldIndex);
    items.insert(newIndex, moved);
    setState(() => _draftOrder = items);
    final result = await ref.read(reorderCategoriesProvider).call(
          type: _type,
          orderedIds: items.map((item) => item.id).toList(),
        );
    if (!mounted) return;
    if (result.isFailure) {
      setState(() => _draftOrder = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.failure.message)));
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    setState(() => _draftOrder = null);
  }

  Future<void> _openActions(Category category) async {
    final action = await showAppActionSheet<String>(
      context: context,
      title: category.name,
      items: const [
        AppActionSheetItem(value: 'rename', label: '重命名', icon: Icons.edit_rounded),
        AppActionSheetItem(value: 'delete', label: '删除', icon: Icons.delete_outline_rounded, destructive: true),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'rename':
        final updated = await showCategoryEditor(context: context, type: category.type, category: category);
        if (updated != null && mounted) {
          ref.read(ledgerTickProvider.notifier).bump();
        }
      case 'delete':
        await _delete(category);
    }
  }

  Future<void> _delete(Category category) async {
    final usage = await ref.read(ledgerRepositoryProvider).countCategoryUsage(category.id);
    if (!mounted) return;
    final message = usage > 0
        ? '删除后，已有的 $usage 笔记录会改到同类型的其他分类。'
        : '删除后，记账时将不再出现这个分类。';
    await showAppConfirmDialog(
      context: context,
      title: '删除「${category.name}」？',
      message: message,
      confirmLabel: '删除',
      destructive: true,
      onConfirm: () async {
        final result = await ref.read(deleteCategoryProvider).call(category.id);
        if (result.isFailure) {
          throw result.failure;
        }
        ref.read(ledgerTickProvider.notifier).bump();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('分类管理'),
        actions: [
          IconButton(
            tooltip: '新增分类',
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _buildBody(categoriesAsync),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: AppButton(
            label: '新增分类',
            filled: true,
            expand: true,
            icon: Icons.add_rounded,
            onPressed: _add,
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AsyncValue<List<Category>> categoriesAsync) {
    if (categoriesAsync.hasError && !categoriesAsync.hasValue) {
      return AppError(
        message: '${categoriesAsync.error}',
        onRetry: () => ref.invalidate(categoriesProvider),
      );
    }
    if (!categoriesAsync.hasValue) {
      return const SkeletonList();
    }
    final sameType = _visibleCategories(categoriesAsync.requireValue);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                _TypeTab(
                  label: '支出',
                  selected: _type == TransactionType.expense,
                  onTap: () => setState(() {
                    _type = TransactionType.expense;
                    _draftOrder = null;
                  }),
                ),
                _TypeTab(
                  label: '收入',
                  selected: _type == TransactionType.income,
                  onTap: () => setState(() {
                    _type = TransactionType.income;
                    _draftOrder = null;
                  }),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            buildDefaultDragHandles: false,
            itemCount: sameType.length,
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
              final item = sameType[index];
              final visual = categoryVisual(item.id);
              return Padding(
                key: ValueKey(item.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    onTap: () => _openActions(item),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: visual.tint.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(visual.icon, color: visual.tint, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                          ),
                          ReorderableDelayedDragStartListener(
                            index: index,
                            child: Semantics(
                              label: '长按拖动排序',
                              button: true,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Icon(
                                  Icons.drag_indicator_rounded,
                                  color: AppTheme.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

Future<Category?> showCategoryEditor({
  required BuildContext context,
  required TransactionType type,
  Category? category,
}) {
  return showAppBottomSheet<Category>(
    context: context,
    builder: (context) => CategoryEditorSheet(type: type, category: category),
  );
}

class CategoryEditorSheet extends ConsumerStatefulWidget {
  const CategoryEditorSheet({
    super.key,
    required this.type,
    this.category,
  });

  final TransactionType type;
  final Category? category;

  @override
  ConsumerState<CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends ConsumerState<CategoryEditorSheet> {
  late final TextEditingController _name;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(saveCategoryProvider).call(
          id: widget.category?.id,
          name: _name.text,
          type: widget.category?.type ?? widget.type,
        );
    if (!mounted) return;
    if (result.isFailure) {
      setState(() {
        _saving = false;
        _error = result.failure.message;
      });
      return;
    }
    Navigator.pop(context, result.requireValue);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.category != null;
    return AppSheetScaffold(
      title: editing ? '重命名分类' : '新增${widget.type.label}分类',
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
            controller: _name,
            autofocus: true,
            maxLength: 8,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: '分类名称',
              hintText: '例如：宠物、旅行',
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

class _TypeTab extends StatelessWidget {
  const _TypeTab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppTheme.secondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
