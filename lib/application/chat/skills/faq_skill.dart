import 'dart:convert';

import '../../../core/result/result.dart';
import '../../../domain/chat/entities/chat_faq.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/chat/ports/chat_faq_store.dart';
import '../chat_faq_commands.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class FaqSkill implements ChatSkillPlugin {
  FaqSkill({
    required ChatFaqStore store,
    required SaveChatFaq saveFaq,
    required ReorderChatFaqs reorderFaqs,
  })  : _store = store,
        _saveFaq = saveFaq,
        _reorderFaqs = reorderFaqs;

  final ChatFaqStore _store;
  final SaveChatFaq _saveFaq;
  final ReorderChatFaqs _reorderFaqs;

  @override
  ChatSkill get skill => ChatSkillCatalog.faqs;

  @override
  List<ChatToolPlugin> get tools => [
        _ListFaqsTool(_store),
        _AddFaqTool(_store, _saveFaq),
        _UpdateFaqTool(_store, _saveFaq),
        _DeleteFaqTool(_store),
        _ReorderFaqsTool(_store, _reorderFaqs),
        _ResetFaqsTool(),
      ];
}

class _ListFaqsTool implements ChatToolPlugin {
  _ListFaqsTool(this._store);

  final ChatFaqStore _store;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_faqs',
        title: '列出常见问题',
        skillId: ChatSkillCatalog.faqs.id,
        description: '列出聊天快捷提问及顺序。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final faqs = [...await _store.load()]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return ChatToolOutcome(
      content: jsonEncode({
        'faqs': [
          for (var i = 0; i < faqs.length; i++)
            {'id': faqs[i].id, 'text': faqs[i].text, 'order': i + 1},
        ],
      }),
    );
  }
}

class _AddFaqTool implements ChatToolPlugin {
  _AddFaqTool(this._store, this._saveFaq);

  final ChatFaqStore _store;
  final SaveChatFaq _saveFaq;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'add_faq',
        title: '新增常见问题',
        skillId: ChatSkillCatalog.faqs.id,
        description: '新增一条聊天快捷提问。最多 40 个字。',
        parameters: objectSchema(
          required: ['text'],
          properties: {'text': stringProp('常见问题内容')},
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final text = ChatToolArgs(args).string('text');
    final existing = (await _store.load()).where((item) => item.text == text.trim());
    if (existing.isNotEmpty) {
      final faq = existing.first;
      return ChatToolOutcome(
        content: jsonEncode({
          'ok': true,
          'existed': true,
          'id': faq.id,
          'text': faq.text,
        }),
      );
    }
    final saved = await _saveFaq.call(text: text);
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final faq = saved.requireValue;
    return ChatToolOutcome(
      mutatedSettings: true,
      content: jsonEncode({'ok': true, 'id': faq.id, 'text': faq.text}),
    );
  }
}

class _UpdateFaqTool implements ChatToolPlugin {
  _UpdateFaqTool(this._store, this._saveFaq);

  final ChatFaqStore _store;
  final SaveChatFaq _saveFaq;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'update_faq',
        title: '修改常见问题',
        skillId: ChatSkillCatalog.faqs.id,
        description: '修改一条已有常见问题。先列出常见问题确认原文。',
        parameters: objectSchema(
          required: ['text', 'newText'],
          properties: {
            'text': stringProp('当前常见问题原文或 id'),
            'newText': stringProp('新的常见问题，最多 40 个字'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final faq = _matchFaq(await _store.load(), parsed.string('text'));
    if (faq == null) {
      return const ChatToolOutcome(content: '没有找到这条常见问题，请先列出常见问题。');
    }
    final saved = await _saveFaq.call(id: faq.id, text: parsed.string('newText'));
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = saved.requireValue;
    return ChatToolOutcome(
      mutatedSettings: true,
      content: jsonEncode({'ok': true, 'id': updated.id, 'text': updated.text}),
    );
  }
}

class _DeleteFaqTool implements ChatToolPlugin {
  _DeleteFaqTool(this._store);

  final ChatFaqStore _store;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'delete_faq',
        title: '删除常见问题',
        skillId: ChatSkillCatalog.faqs.id,
        description: '申请删除一条常见问题。真正删除要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['text'],
          properties: {'text': stringProp('常见问题原文或 id')},
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final faq = _matchFaq(await _store.load(), ChatToolArgs(args).string('text'));
    if (faq == null) {
      return const ChatToolOutcome(content: '没有找到这条常见问题，请先列出常见问题。');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.deleteFaq,
        title: '确认删除这条常见问题？',
        detail: faq.text,
        payload: {'id': faq.id},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'id': faq.id,
        'text': faq.text,
        'message': '删除常见问题前需要用户确认，这条还在。',
      }),
    );
  }
}

class _ReorderFaqsTool implements ChatToolPlugin {
  _ReorderFaqsTool(this._store, this._reorderFaqs);

  final ChatFaqStore _store;
  final ReorderChatFaqs _reorderFaqs;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'reorder_faqs',
        title: '排序常见问题',
        skillId: ChatSkillCatalog.faqs.id,
        description: '调整常见问题顺序。可给出完整顺序，或把某条移到指定位置。',
        parameters: objectSchema(
          properties: {
            'texts': stringProp('完整顺序，用逗号分隔'),
            'names': stringProp('完整顺序，用逗号分隔'),
            'text': stringProp('要移动的常见问题原文或 id'),
            'position': {'type': 'integer', 'description': '目标位置，从 1 开始'},
            'before': stringProp('移到这条前面'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final faqs = [...await _store.load()]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final ordered = _resolveFaqOrder(faqs, parsed);
    if (ordered == null) {
      return const ChatToolOutcome(content: '请先列出常见问题，并给出完整顺序，或指定要移动的问题和目标位置。');
    }
    final saved = await _reorderFaqs.call([for (final item in ordered) item.id]);
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = [...await _store.load()]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return ChatToolOutcome(
      mutatedSettings: true,
      content: jsonEncode({
        'ok': true,
        'faqs': [
          for (var i = 0; i < updated.length; i++) {'text': updated[i].text, 'order': i + 1},
        ],
      }),
    );
  }
}

class _ResetFaqsTool implements ChatToolPlugin {
  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'reset_faqs',
        title: '恢复默认常见问题',
        skillId: ChatSkillCatalog.faqs.id,
        description: '申请把常见问题恢复成默认列表。真正恢复要等用户在聊天里确认。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    return ChatToolOutcome(
      pending: const ChatPendingAction(
        kind: ChatPendingKind.resetFaqs,
        title: '确认恢复默认常见问题？',
        detail: '会替换当前全部常见问题',
        payload: {},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'message': '恢复默认常见问题前需要用户确认，当前列表还在。',
      }),
    );
  }
}

List<ChatFaq>? _resolveFaqOrder(List<ChatFaq> faqs, ChatToolArgs parsed) {
  final named = parsed.namesFor('texts');
  final texts = named.isNotEmpty ? named : parsed.names();
  if (texts.isNotEmpty) {
    if (texts.length != faqs.length) return null;
    final ordered = <ChatFaq>[];
    final used = <String>{};
    for (final text in texts) {
      final faq = _matchFaq(faqs, text);
      if (faq == null || !used.add(faq.id)) return null;
      ordered.add(faq);
    }
    return ordered;
  }
  final current = _matchFaq(faqs, parsed.string('text'));
  if (current == null) return null;
  final next = [...faqs]..removeWhere((item) => item.id == current.id);
  final before = _matchFaq(faqs, parsed.string('before'));
  if (before != null && before.id != current.id) {
    final index = next.indexWhere((item) => item.id == before.id);
    if (index < 0) return null;
    next.insert(index, current);
    return next;
  }
  final position = parsed.integer('position');
  if (position == null || position < 1 || position > faqs.length) return null;
  next.insert(position - 1, current);
  return next;
}

ChatFaq? _matchFaq(List<ChatFaq> faqs, String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  for (final item in faqs) {
    if (item.id == text || item.text == text) return item;
  }
  final fuzzy = [
    for (final item in faqs)
      if (text.contains(item.text) || item.text.contains(text)) item,
  ];
  return fuzzy.length == 1 ? fuzzy.single : null;
}
