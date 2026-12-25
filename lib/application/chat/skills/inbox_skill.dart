import 'dart:convert';

import '../../../core/money/money.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/local_time.dart';
import '../../../domain/capture/services/categorizer.dart';
import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/entities/account.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../capture/capture_commands.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class InboxSkill implements ChatSkillPlugin {
  InboxSkill({
    required LedgerRepository repository,
    required ConfirmDraft confirmDraft,
    required UpdateDraft updateDraft,
    required Clock clock,
  })  : _repository = repository,
        _confirmDraft = confirmDraft,
        _updateDraft = updateDraft,
        _clock = clock,
        _categorizer = Categorizer(repository);

  final LedgerRepository _repository;
  final ConfirmDraft _confirmDraft;
  final UpdateDraft _updateDraft;
  final Clock _clock;
  final Categorizer _categorizer;

  @override
  ChatSkill get skill => ChatSkillCatalog.inbox;

  @override
  List<ChatToolPlugin> get tools => [
        _ListPendingDraftsTool(_repository),
        _UpdateDraftTool(this),
        _ConfirmDraftTool(this),
        _DiscardDraftTool(_repository),
      ];
}

class _ListPendingDraftsTool implements ChatToolPlugin {
  _ListPendingDraftsTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'list_pending_drafts',
        title: '待确认账单',
        skillId: ChatSkillCatalog.inbox.id,
        description: '列出识别后还需要用户确认的账单草稿，包含草稿 id。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final drafts = await _repository.listPendingDrafts();
    return ChatToolOutcome(
      draft: drafts.isEmpty ? null : drafts.first,
      content: jsonEncode({
        'count': drafts.length,
        'drafts': [
          for (final draft in drafts.take(12))
            {
              'id': draft.id,
              'merchant': draft.merchant,
              'amount': draft.amount.formatYuan(),
              'type': draft.type.label,
              'reason': draft.reason,
            },
        ],
      }),
    );
  }
}

class _UpdateDraftTool implements ChatToolPlugin {
  _UpdateDraftTool(this._skill);

  final InboxSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'update_draft',
        title: '修改草稿',
        skillId: ChatSkillCatalog.inbox.id,
        description: '按草稿 id 修改待确认账单。必须先列出草稿并确认唯一 id。',
        parameters: objectSchema(
          required: ['id'],
          properties: {
            'id': stringProp('草稿 id'),
            'type': stringProp('expense / income / transfer / refund'),
            'amountYuan': stringProp('新金额'),
            'merchant': stringProp('新商户'),
            'category': stringProp('新分类名'),
            'account': stringProp('新支付方式名'),
            'counterAccount': stringProp('转账转入方式'),
            'occurredAt': stringProp('新时间'),
            'note': stringProp('新备注'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final parsed = ChatToolArgs(args);
    final current = await _skill._repository.findDraft(parsed.string('id'));
    if (current == null || current.status != DraftStatus.pending) {
      return const ChatToolOutcome(content: '没有找到这条待确认账单，请先列出草稿并确认 id。');
    }
    final accounts = await _skill._repository.listAccounts();
    final categories = await _skill._repository.listCategories();
    final type = parsed.type() ?? current.type;
    final account = _matchAccount(accounts, parsed.string('account')) ??
        accounts.where((item) => item.id == current.accountId).firstOrNull ??
        (accounts.isEmpty ? null : accounts.first);
    if (account == null) {
      return const ChatToolOutcome(content: '请先添加支付方式。');
    }
    final counterName = parsed.string('counterAccount');
    final counter = type == TransactionType.transfer
        ? (_matchAccount(accounts, counterName) ??
            accounts.where((item) => item.id == current.counterAccountId).firstOrNull)
        : null;
    Money amount = current.amount;
    if (parsed.string('amountYuan').isNotEmpty) {
      final parsedAmount = Money.parseYuan(parsed.string('amountYuan'));
      if (parsedAmount.isFailure) {
        return ChatToolOutcome(content: parsedAmount.failure.message);
      }
      amount = parsedAmount.requireValue;
    }
    final categoryId = parsed.string('category').isEmpty
        ? current.categoryId
        : await _skill._categorizer.resolve(
            merchant: parsed.string('merchant').isEmpty ? current.merchant : parsed.string('merchant'),
            type: type,
            categories: categories,
            categoryHint: parsed.string('category'),
          );
    var occurredAt = parsed.time('occurredAt') ?? current.occurredAt;
    if (isAfterToday(occurredAt, _skill._clock.now())) {
      occurredAt = _skill._clock.now();
    }
    final saved = await _skill._updateDraft.call(
      current.copyWith(
        type: type,
        amount: amount,
        accountId: account.id,
        counterAccountId: counter?.id,
        categoryId: categoryId,
        merchant: parsed.string('merchant').isEmpty ? current.merchant : parsed.string('merchant'),
        note: parsed.raw.containsKey('note') ? parsed.string('note') : current.note,
        occurredAt: occurredAt,
      ),
    );
    return saved.fold(
      (draft) => ChatToolOutcome(
        draft: draft,
        mutatedLedger: true,
        content: jsonEncode({
          'ok': true,
          'id': draft.id,
          'amount': draft.amount.formatYuan(),
          'merchant': draft.merchant,
        }),
      ),
      (failure) => ChatToolOutcome(content: failure.message),
    );
  }
}

class _ConfirmDraftTool implements ChatToolPlugin {
  _ConfirmDraftTool(this._skill);

  final InboxSkill _skill;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'confirm_draft',
        title: '确认入账',
        skillId: ChatSkillCatalog.inbox.id,
        description: '按草稿 id 把待确认账单记入账本。必须先列出草稿并确认唯一 id。',
        parameters: objectSchema(
          required: ['id'],
          properties: {
            'id': stringProp('草稿 id'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final current = await _skill._repository.findDraft(ChatToolArgs(args).string('id'));
    if (current == null || current.status != DraftStatus.pending) {
      return const ChatToolOutcome(content: '没有找到这条待确认账单，请先列出草稿并确认 id。');
    }
    final saved = await _skill._confirmDraft.call(current);
    return saved.fold(
      (tx) => ChatToolOutcome(
        recorded: tx,
        mutatedLedger: true,
        recordAction: ChatRecordAction.created,
        content: jsonEncode({
          'ok': true,
          'id': tx.id,
          'amount': tx.amount.formatYuan(),
          'merchant': tx.merchant,
        }),
      ),
      (failure) => ChatToolOutcome(content: failure.message),
    );
  }
}

class _DiscardDraftTool implements ChatToolPlugin {
  _DiscardDraftTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'discard_draft',
        title: '丢弃草稿',
        skillId: ChatSkillCatalog.inbox.id,
        description: '按草稿 id 申请丢弃待确认账单。真正丢弃要等用户在聊天里确认。',
        parameters: objectSchema(
          required: ['id'],
          properties: {
            'id': stringProp('草稿 id'),
          },
        ),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final current = await _repository.findDraft(ChatToolArgs(args).string('id'));
    if (current == null || current.status != DraftStatus.pending) {
      return const ChatToolOutcome(content: '没有找到这条待确认账单，请先列出草稿并确认 id。');
    }
    return ChatToolOutcome(
      draft: current,
      pending: ChatPendingAction(
        kind: ChatPendingKind.discardDraft,
        title: '确认丢弃这条待确认账单？',
        detail: '${current.merchant} ${current.amount.formatYuan()}',
        payload: {'id': current.id},
      ),
      content: jsonEncode({
        'ok': false,
        'needsConfirmation': true,
        'id': current.id,
        'merchant': current.merchant,
        'amount': current.amount.formatYuan(),
        'message': '丢弃前需要用户确认，草稿还在。',
      }),
    );
  }
}

Account? _matchAccount(List<Account> accounts, String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  for (final account in accounts) {
    if (account.name == text || account.id == text) return account;
  }
  for (final account in accounts) {
    if (text.contains(account.name) || account.name.contains(text)) return account;
  }
  return null;
}
