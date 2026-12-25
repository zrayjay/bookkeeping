import 'dart:convert';

import '../../../core/result/result.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/account.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../ledger/account_commands.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class AccountSkill implements ChatSkillPlugin {
  AccountSkill({
    required LedgerRepository repository,
    required SaveAccount saveAccount,
    required ReorderAccounts reorderAccounts,
  })  : _repository = repository,
        _saveAccount = saveAccount,
        _reorderAccounts = reorderAccounts;

  final LedgerRepository _repository;
  final SaveAccount _saveAccount;
  final ReorderAccounts _reorderAccounts;

  @override
  ChatSkill get skill => ChatSkillCatalog.accounts;

  @override
  List<ChatToolPlugin> get tools => [
        _ListAccountsTool(_repository),
        _AddAccountTool(_repository, _saveAccount),
        _RenameAccountTool(_repository, _saveAccount),
        _DeleteAccountTool(_repository),
        _ReorderAccountsTool(_repository, _reorderAccounts),
      ];
}

class _ListAccountsTool implements ChatToolPlugin {
  _ListAccountsTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_accounts',
        title: '列出支付方式',
        skillId: ChatSkillCatalog.accounts.id,
        description: '列出当前可用的支付方式名称和顺序。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final accounts = await _repository.listAccounts();
    return ChatToolOutcome(
      content: jsonEncode({
        'accounts': [
          for (var i = 0; i < accounts.length; i++)
            {'id': accounts[i].id, 'name': accounts[i].name, 'order': i + 1},
        ],
      }),
    );
  }
}

class _AddAccountTool implements ChatToolPlugin {
  _AddAccountTool(this._repository, this._saveAccount);

  final LedgerRepository _repository;
  final SaveAccount _saveAccount;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'add_account',
        title: '新增支付方式',
        skillId: ChatSkillCatalog.accounts.id,
        description: '新增一个支付方式。名称最多 12 个字。',
        parameters: objectSchema(
          required: ['name'],
          properties: {
            'name': stringProp('支付方式名称'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final name = ChatToolArgs(args).string('name');
    final existing = (await _repository.listAccounts()).where((item) => item.name == name);
    if (existing.isNotEmpty) {
      final account = existing.first;
      return ChatToolOutcome(
        content: jsonEncode({'ok': true, 'existed': true, 'id': account.id, 'name': account.name}),
      );
    }
    final saved = await _saveAccount.call(name: name);
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final account = saved.requireValue;
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({'ok': true, 'id': account.id, 'name': account.name}),
    );
  }
}

class _RenameAccountTool implements ChatToolPlugin {
  _RenameAccountTool(this._repository, this._saveAccount);

  final LedgerRepository _repository;
  final SaveAccount _saveAccount;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'rename_account',
        title: '改名支付方式',
        skillId: ChatSkillCatalog.accounts.id,
        description: '把已有支付方式改成新名称。先列出支付方式确认现有名称。',
        parameters: objectSchema(
          required: ['name', 'newName'],
          properties: {
            'name': stringProp('当前支付方式名称或 id'),
            'newName': stringProp('新名称，最多 12 个字'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final account = matchAccount(await _repository.listAccounts(), parsed.string('name'));
    if (account == null) {
      return const ChatToolOutcome(content: '没有找到这个支付方式，请先列出支付方式。');
    }
    final saved = await _saveAccount.call(id: account.id, name: parsed.string('newName'));
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = saved.requireValue;
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({'ok': true, 'id': updated.id, 'name': updated.name}),
    );
  }
}

class _DeleteAccountTool implements ChatToolPlugin {
  _DeleteAccountTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'delete_account',
        title: '删除支付方式',
        skillId: ChatSkillCatalog.accounts.id,
        description: '申请删除一个支付方式。已有账单会改到其他支付方式。真正删除要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['name'],
          properties: {
            'name': stringProp('支付方式名称或 id'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final accounts = await _repository.listAccounts();
    final account = matchAccount(accounts, ChatToolArgs(args).string('name'));
    if (account == null) {
      return const ChatToolOutcome(content: '没有找到这个支付方式，请先列出支付方式。');
    }
    if (accounts.length <= 1) {
      return const ChatToolOutcome(content: '至少保留一个支付方式');
    }
    return ChatToolOutcome(
      pending: ChatPendingAction(
        kind: ChatPendingKind.deleteAccount,
        title: '确认删除这个支付方式？',
        detail: account.name,
        payload: {'id': account.id},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'id': account.id,
        'name': account.name,
        'message': '删除支付方式前需要用户确认，支付方式还在。',
      }),
    );
  }
}

class _ReorderAccountsTool implements ChatToolPlugin {
  _ReorderAccountsTool(this._repository, this._reorderAccounts);

  final LedgerRepository _repository;
  final ReorderAccounts _reorderAccounts;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'reorder_accounts',
        title: '排序支付方式',
        skillId: ChatSkillCatalog.accounts.id,
        description: '调整支付方式展示顺序。可给出完整名称顺序，或把某个支付方式移到指定位置。',
        parameters: objectSchema(
          properties: {
            'names': stringProp('完整顺序，用逗号分隔，例如 微信,支付宝,现金,银行卡'),
            'name': stringProp('要移动的支付方式名称或 id'),
            'position': {'type': 'integer', 'description': '目标位置，从 1 开始'},
            'before': stringProp('移到这个支付方式前面'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final accounts = await _repository.listAccounts();
    final ordered = _resolveAccountOrder(accounts, parsed);
    if (ordered == null) {
      return const ChatToolOutcome(content: '请先列出支付方式，并给出完整顺序，或指定要移动的支付方式和目标位置。');
    }
    final saved = await _reorderAccounts.call([for (final item in ordered) item.id]);
    if (saved is Failure) {
      return ChatToolOutcome(content: saved.failure.message);
    }
    final updated = await _repository.listAccounts();
    return ChatToolOutcome(
      mutatedLedger: true,
      content: jsonEncode({
        'ok': true,
        'accounts': [
          for (var i = 0; i < updated.length; i++) {'name': updated[i].name, 'order': i + 1},
        ],
      }),
    );
  }
}

List<Account>? _resolveAccountOrder(List<Account> accounts, ChatToolArgs parsed) {
  final names = parsed.names();
  if (names.isNotEmpty) {
    if (names.length != accounts.length) return null;
    final ordered = <Account>[];
    final used = <String>{};
    for (final name in names) {
      final account = matchAccount(accounts, name);
      if (account == null || !used.add(account.id)) return null;
      ordered.add(account);
    }
    return ordered;
  }
  final current = matchAccount(accounts, parsed.string('name'));
  if (current == null) return null;
  final next = [...accounts]..removeWhere((item) => item.id == current.id);
  final before = matchAccount(accounts, parsed.string('before'));
  if (before != null && before.id != current.id) {
    final index = next.indexWhere((item) => item.id == before.id);
    if (index < 0) return null;
    next.insert(index, current);
    return next;
  }
  final position = parsed.integer('position');
  if (position == null || position < 1 || position > accounts.length) return null;
  next.insert(position - 1, current);
  return next;
}

Account? matchAccount(List<Account> accounts, String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  for (final account in accounts) {
    if (account.name == text || account.id == text) return account;
  }
  final fuzzy = [
    for (final account in accounts)
      if (text.contains(account.name) || account.name.contains(text)) account,
  ];
  return fuzzy.length == 1 ? fuzzy.single : null;
}
