import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/category_icon_catalog.dart';
import '../../app/theme/category_visuals.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/skeleton_loading.dart';
import '../../domain/ledger/category_icon_keys.dart';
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
      showAppToast(context, result.failure.message, tone: AppToastTone.error);
      return;
    }
    ref.read(ledgerTickProvider.notifier).bump();
    setState(() => _draftOrder = null);
  }

  Future<void> _edit(Category category) async {
    final updated = await showCategoryEditor(context: context, type: category.type, category: category);
    if (updated != null && mounted) {
      ref.read(ledgerTickProvider.notifier).bump();
    }
  }

  bool _isCustom(Category category) => category.id.startsWith('custom_');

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
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('分类管理'),
        backgroundColor: AppTheme.surface,
      ),
      body: _buildBody(categoriesAsync),
      bottomNavigationBar: Material(
        color: AppTheme.surface,
        child: SafeArea(
          top: false,
          child: InkWell(
            onTap: _add,
            child: const SizedBox(
              height: 56,
              child: Center(
                child: Text(
                  '+ 添加分类',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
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
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.chip,
              borderRadius: BorderRadius.circular(22),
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
        const Divider(height: 1, color: AppTheme.line),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: sameType.length,
            onReorder: _reorder,
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final t = Curves.easeOut.transform(animation.value);
                  return Material(
                    color: AppTheme.surface,
                    elevation: 8 * t,
                    shadowColor: const Color(0x33101828),
                    child: child,
                  );
                },
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final item = sameType[index];
              return _CategoryManageTile(
                key: ValueKey(item.id),
                category: item,
                index: index,
                custom: _isCustom(item),
                showDivider: index != sameType.length - 1,
                onEdit: () => _edit(item),
                onDelete: () => _delete(item),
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
  return Navigator.of(context).push<Category>(
    MaterialPageRoute(
      builder: (_) => CategoryEditorPage(type: type, category: category),
    ),
  );
}

class CategoryEditorPage extends ConsumerStatefulWidget {
  const CategoryEditorPage({
    super.key,
    required this.type,
    this.category,
  });

  final TransactionType type;
  final Category? category;

  @override
  ConsumerState<CategoryEditorPage> createState() => _CategoryEditorPageState();
}

class _CategoryEditorPageState extends ConsumerState<CategoryEditorPage> {
  late final TextEditingController _name;
  late String _iconKey;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
    final current = widget.category;
    _iconKey = current == null
        ? defaultIconKeyForCategory(null, income: widget.type == TransactionType.income)
        : (current.iconKey.trim().isEmpty
            ? defaultIconKeyForCategory(current.id, income: current.type == TransactionType.income)
            : current.iconKey);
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
          iconKey: _iconKey,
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
    final selected = categoryIconOption(_iconKey);
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: Text(editing ? '编辑分类' : '添加${widget.type.label}分类'),
        backgroundColor: AppTheme.surface,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: AppTheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(selected.icon, color: Colors.white, size: 40),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            autofocus: !editing,
            maxLength: 8,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: '分类名称',
              hintText: '输入分类名称（不超过8个字）',
              counterText: '',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppTheme.expense)),
          ],
          const SizedBox(height: 8),
          for (final group in categoryIconGroupsForPicker()) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 12, top: 14),
              child: Center(
                child: Text(
                  group.title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.muted),
                ),
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: group.icons.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
              ),
              itemBuilder: (context, index) {
                final option = group.icons[index];
                final active = option.key == _iconKey;
                return Tooltip(
                  message: option.label,
                  child: InkWell(
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setState(() => _iconKey = option.key);
                    },
                    customBorder: const CircleBorder(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: active ? AppTheme.primary : AppTheme.chip,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        option.icon,
                        color: active ? Colors.white : AppTheme.secondary,
                        size: 24,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: AppButton(
            label: editing ? '保存' : '添加',
            filled: true,
            expand: true,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ),
      ),
    );
  }
}

class _CategoryManageTile extends StatefulWidget {
  const _CategoryManageTile({
    super.key,
    required this.category,
    required this.index,
    required this.custom,
    required this.showDivider,
    required this.onEdit,
    required this.onDelete,
  });

  final Category category;
  final int index;
  final bool custom;
  final bool showDivider;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_CategoryManageTile> createState() => _CategoryManageTileState();
}

class _CategoryManageTileState extends State<_CategoryManageTile> {
  static const _actionWidth = 88.0;
  double _offset = 0;

  bool get _open => _offset <= -_actionWidth + 0.5;

  void _close() {
    if (_offset == 0) return;
    setState(() => _offset = 0);
  }

  void _handleEdit() {
    if (_open) {
      _close();
      return;
    }
    widget.onEdit();
  }

  @override
  Widget build(BuildContext context) {
    final visual = categoryVisual(widget.category.id, iconKey: widget.category.iconKey);
    return ClipRect(
      child: Stack(
        children: [
          if (_offset < 0)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: _actionWidth,
                  child: Material(
                    color: AppTheme.expense,
                    child: InkWell(
                      onTap: () {
                        _close();
                        widget.onDelete();
                      },
                      child: const Center(
                        child: Text(
                          '删除',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          GestureDetector(
            onHorizontalDragUpdate: (details) {
              setState(() {
                _offset = (_offset + details.delta.dx).clamp(-_actionWidth, 0);
              });
            },
            onHorizontalDragEnd: (details) {
              final shouldOpen = _offset < -_actionWidth / 2 || (details.primaryVelocity ?? 0) < -240;
              setState(() => _offset = shouldOpen ? -_actionWidth : 0);
            },
            child: Transform.translate(
              offset: Offset(_offset, 0),
              child: Material(
                color: AppTheme.surface,
                child: InkWell(
                  onTap: _handleEdit,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: '删除分类',
                              onPressed: widget.onDelete,
                              visualDensity: VisualDensity.compact,
                              icon: Container(
                                width: 22,
                                height: 22,
                                decoration: const BoxDecoration(
                                  color: AppTheme.expense,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.remove, color: Colors.white, size: 16),
                              ),
                            ),
                            Icon(visual.icon, color: visual.tint, size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: widget.category.name,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.ink),
                                    ),
                                    if (widget.custom)
                                      const TextSpan(
                                        text: '（自定义）',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppTheme.muted),
                                      ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (widget.custom)
                              IconButton(
                                tooltip: '编辑分类',
                                onPressed: _handleEdit,
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.settings_outlined, color: AppTheme.muted, size: 20),
                              ),
                            ReorderableDelayedDragStartListener(
                              index: widget.index,
                              child: Semantics(
                                label: '长按拖动排序',
                                button: true,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  child: Icon(Icons.drag_handle_rounded, color: AppTheme.muted),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.showDivider)
                        const Divider(height: 1, indent: 56, color: AppTheme.line),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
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
