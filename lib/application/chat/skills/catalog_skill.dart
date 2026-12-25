import 'dart:convert';

import '../../../core/result/result.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/category_icon_keys.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../ledger/category_commands.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class CatalogSkill implements ChatSkillPlugin {
  CatalogSkill({
    required LedgerRepository repository,
    required SaveCategory saveCategory,
    required ReorderCategories reorderCategories,
  })  : _repository = repository,
        _saveCategory = saveCategory,
        _reorderCategories = reorderCategories;

  final LedgerRepository _repository;
  final SaveCategory _saveCategory;
  final ReorderCategories _reorderCategories;

  @override
  ChatSkill get skill => ChatSkillCatalog.catalog;

  @override
  List<ChatToolPlugin> get tools => [
        _ListCategoriesTool(_repository),
        _AddCategoryTool(_repository, _saveCategory),
        _RenameCategoryTool(_repository, _saveCategory),
        _DeleteCategoryTool(_repository),
        _ReorderCategoriesTool(_repository, _reorderCategories),
        _ListCategoryIconsTool(),
        _SetCategoryIconTool(_repository, _saveCategory),
      ];
}

class _ListCategoriesTool implements ChatToolPlugin {
  _ListCategoriesTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_categories',
        title: '列出分类',
        skillId: ChatSkillCatalog.catalog.id,
        description: '列出当前支出和收入分类及顺序。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final categories = await _repository.listCategories();
    final expense = [
      for (final item in categories)
        if (item.type == TransactionType.expense) item,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final income = [
      for (final item in categories)
        if (item.type == TransactionType.income) item,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return ChatToolOutcome(
      content: jsonEncode({
        'expense': [
          for (var i = 0; i < expense.length; i++)
            {
              'id': expense[i].id,
              'name': expense[i].name,
              'order': i + 1,
              'icon': expense[i].iconKey,
              'iconLabel': categoryIconLabel(expense[i].iconKey),
            },
        ],
        'income': [
          for (var i = 0; i < income.length; i++)
            {
              'id': income[i].id,
              'name': income[i].name,
              'order': i + 1,
              'icon': income[i].iconKey,
              'iconLabel': categoryIconLabel(income[i].iconKey),
            },
        ],
      }),
    );
  }
}

class _AddCategoryTool implements ChatToolPlugin {
  _AddCategoryTool(this._repository, this._saveCategory);

  final LedgerRepository _repository;
  final SaveCategory _saveCategory;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'add_category',
        title: '新增分类',
        skillId: ChatSkillCatalog.catalog.id,
        description: '新增一个支出或收入分类。名称最多 8 个字。可同时指定图标名称或图标 key。',
        parameters: objectSchema(
          required: ['name', 'type'],
          properties: {
            'name': stringProp('分类名称'),
            'type': stringProp('expense 或 income'),
            'icon': stringProp('可选图标名称或 key，如 餐饮 / restaurant'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final type = parsed.type() ?? TransactionType.expense;
    final name = parsed.string('name');
    final existing = (await _repository.listCategories()).where(
      (item) => item.type == type && item.name == name,
    );
    if (existing.isNotEmpty) {
      final category = existing.first;
      return ChatToolOutcome(
        content: jsonEncode({
          'ok': true,
          'existed': true,
          'id': category.id,
          'name': category.name,
          'type': category.type.label,
        }),
      );
    }
    final iconRaw = parsed.string('icon');
    String? iconKey;
    if (iconRaw.isNotEmpty) {
      iconKey = resolveCategoryIconKey(iconRaw);
      if (iconKey == null) {
        return ChatToolOutcome(
          content: isAmbiguousCategoryIcon(iconRaw)
              ? '这个图标名称不唯一，请改用图标 key。'
              : '没有找到这个分类图标，请先列出可用图标。',
        );
      }
    }
    final saved = await _saveCategory.call(name: name, type: type, iconKey: iconKey);
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final category = saved.requireValue;
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'id': category.id,
        'name': category.name,
        'type': category.type.label,
        'icon': category.iconKey,
        'iconLabel': categoryIconLabel(category.iconKey),
      }),
    );
  }
}

class _RenameCategoryTool implements ChatToolPlugin {
  _RenameCategoryTool(this._repository, this._saveCategory);

  final LedgerRepository _repository;
  final SaveCategory _saveCategory;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'rename_category',
        title: '改名分类',
        skillId: ChatSkillCatalog.catalog.id,
        description: '把已有分类改成新名称。先列出分类确认现有名称。',
        parameters: objectSchema(
          required: ['name', 'newName'],
          properties: {
            'name': stringProp('当前分类名称或 id'),
            'newName': stringProp('新名称，最多 8 个字'),
            'type': stringProp('expense 或 income，同名时用来区分'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final category = _matchCategory(
      await _repository.listCategories(),
      parsed.string('name'),
      parsed.type(),
    );
    if (category == null) {
      return const ChatToolOutcome(content: '没有找到这个分类，请先列出分类。');
    }
    final saved = await _saveCategory.call(
      id: category.id,
      name: parsed.string('newName'),
      type: category.type,
    );
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = saved.requireValue;
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'id': updated.id,
        'name': updated.name,
        'type': updated.type.label,
      }),
    );
  }
}

class _DeleteCategoryTool implements ChatToolPlugin {
  _DeleteCategoryTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'delete_category',
        title: '删除分类',
        skillId: ChatSkillCatalog.catalog.id,
        description: '申请删除一个分类。已有账单会改到其他分类。真正删除要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['name'],
          properties: {
            'name': stringProp('分类名称或 id'),
            'type': stringProp('expense 或 income，同名时用来区分'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final categories = await _repository.listCategories();
    final category = _matchCategory(categories, parsed.string('name'), parsed.type());
    if (category == null) {
      return const ChatToolOutcome(content: '没有找到这个分类，请先列出分类。');
    }
    final sameType = categories.where((item) => item.type == category.type);
    if (sameType.length <= 1) {
      return ChatToolOutcome(content: '至少保留一个${category.type.label}分类');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.deleteCategory,
        title: '确认删除这个分类？',
        detail: '${category.type.label} · ${category.name}',
        payload: {'id': category.id},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'id': category.id,
        'name': category.name,
        'message': '删除分类前需要用户确认，分类还在。',
      }),
    );
  }
}

class _ReorderCategoriesTool implements ChatToolPlugin {
  _ReorderCategoriesTool(this._repository, this._reorderCategories);

  final LedgerRepository _repository;
  final ReorderCategories _reorderCategories;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'reorder_categories',
        title: '排序分类',
        skillId: ChatSkillCatalog.catalog.id,
        description: '调整支出或收入分类的展示顺序。可给出完整名称顺序，或把某个分类移到指定位置。',
        parameters: objectSchema(
          required: ['type'],
          properties: {
            'type': stringProp('expense 或 income'),
            'names': stringProp('该类型的完整顺序，用逗号分隔'),
            'name': stringProp('要移动的分类名称或 id'),
            'position': {'type': 'integer', 'description': '目标位置，从 1 开始'},
            'before': stringProp('移到这个分类前面'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final all = await _repository.listCategories();
    final type = parsed.type() ?? _inferCategoryType(all, parsed);
    if (type != TransactionType.expense && type != TransactionType.income) {
      return const ChatToolOutcome(content: '请说明要调整支出分类还是收入分类。');
    }
    final categories = [
      for (final item in all)
        if (item.type == type) item,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final ordered = _resolveCategoryOrder(categories, parsed, type!);
    if (ordered == null) {
      return const ChatToolOutcome(content: '请先列出分类，并给出完整顺序，或指定要移动的分类和目标位置。');
    }
    final saved = await _reorderCategories.call(
      type: type,
      orderedIds: [for (final item in ordered) item.id],
    );
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = [
      for (final item in await _repository.listCategories())
        if (item.type == type) item,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'type': type.label,
        'categories': [
          for (var i = 0; i < updated.length; i++) {'name': updated[i].name, 'order': i + 1},
        ],
      }),
    );
  }
}

class _ListCategoryIconsTool implements ChatToolPlugin {
  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_category_icons',
        title: '列出分类图标',
        skillId: ChatSkillCatalog.catalog.id,
        description: '列出可用分类图标。可按分组或关键词筛选。',
        parameters: objectSchema(
          properties: {
            'keyword': stringProp('可选，图标名称、key 或分组名'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final keyword = ChatToolArgs(args).string('keyword');
    final groups = <Map<String, Object>>[];
    for (final group in categoryIconGroups) {
      final icons = [
        for (final key in group.keys)
          if (keyword.isEmpty ||
              group.title.contains(keyword) ||
              key.contains(keyword) ||
              categoryIconLabel(key).contains(keyword) ||
              keyword.contains(categoryIconLabel(key)))
            {'key': key, 'label': categoryIconLabel(key)},
      ];
      if (icons.isEmpty) continue;
      groups.add({'group': group.title, 'icons': icons});
    }
    if (groups.isEmpty) {
      return const ChatToolOutcome(content: '没有找到匹配的分类图标。');
    }
    return ChatToolOutcome(content: jsonEncode({'groups': groups}));
  }
}

class _SetCategoryIconTool implements ChatToolPlugin {
  _SetCategoryIconTool(this._repository, this._saveCategory);

  final LedgerRepository _repository;
  final SaveCategory _saveCategory;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'set_category_icon',
        title: '修改分类图标',
        skillId: ChatSkillCatalog.catalog.id,
        description: '修改已有分类的图标。先确认分类名称，图标可用中文名或 key。',
        parameters: objectSchema(
          required: ['name', 'icon'],
          properties: {
            'name': stringProp('分类名称或 id'),
            'icon': stringProp('图标名称或 key'),
            'type': stringProp('expense 或 income，同名时用来区分'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final category = _matchCategory(
      await _repository.listCategories(),
      parsed.string('name'),
      parsed.type(),
    );
    if (category == null) {
      return const ChatToolOutcome(content: '没有找到这个分类，请先列出分类。');
    }
    final iconRaw = parsed.string('icon');
    final iconKey = resolveCategoryIconKey(iconRaw);
    if (iconKey == null) {
      return ChatToolOutcome(
        content: isAmbiguousCategoryIcon(iconRaw)
            ? '这个图标名称不唯一，请改用图标 key。'
            : '没有找到这个分类图标，请先列出可用图标。',
      );
    }
    final saved = await _saveCategory.call(
      id: category.id,
      name: category.name,
      type: category.type,
      iconKey: iconKey,
    );
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = saved.requireValue;
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'id': updated.id,
        'name': updated.name,
        'icon': updated.iconKey,
        'iconLabel': categoryIconLabel(updated.iconKey),
      }),
    );
  }
}

List<Category>? _resolveCategoryOrder(
  List<Category> categories,
  ChatToolArgs parsed,
  TransactionType type,
) {
  final names = parsed.names();
  if (names.isNotEmpty) {
    if (names.length != categories.length) return null;
    final ordered = <Category>[];
    final used = <String>{};
    for (final name in names) {
      final category = _matchCategory(categories, name, type);
      if (category == null || !used.add(category.id)) return null;
      ordered.add(category);
    }
    return ordered;
  }
  final current = _matchCategory(categories, parsed.string('name'), type);
  if (current == null) return null;
  final next = [...categories]..removeWhere((item) => item.id == current.id);
  final before = _matchCategory(categories, parsed.string('before'), type);
  if (before != null && before.id != current.id) {
    final index = next.indexWhere((item) => item.id == before.id);
    if (index < 0) return null;
    next.insert(index, current);
    return next;
  }
  final position = parsed.integer('position');
  if (position == null || position < 1 || position > categories.length) return null;
  next.insert(position - 1, current);
  return next;
}

TransactionType? _inferCategoryType(List<Category> categories, ChatToolArgs parsed) {
  final names = [
    ...parsed.names(),
    parsed.string('name'),
    parsed.string('before'),
  ].where((item) => item.isNotEmpty);
  final types = <TransactionType>{};
  for (final name in names) {
    final matched = _matchCategory(categories, name, null);
    if (matched != null) types.add(matched.type);
  }
  return types.length == 1 ? types.single : null;
}

Category? _matchCategory(List<Category> categories, String raw, TransactionType? type) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final pool = type == null ? categories : categories.where((item) => item.type == type).toList();
  for (final item in pool) {
    if (item.id == text || item.name == text) return item;
  }
  final fuzzy = [
    for (final item in pool)
      if (text.contains(item.name) || item.name.contains(text)) item,
  ];
  return fuzzy.length == 1 ? fuzzy.single : null;
}
