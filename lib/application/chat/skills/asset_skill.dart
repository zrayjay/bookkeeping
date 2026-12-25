import 'dart:convert';

import '../../../domain/chat/entities/chat_skill.dart';
import '../../../domain/chat/entities/chat_tool.dart';
import '../../../domain/chat/entities/chat_turn.dart';
import '../../../domain/ledger/repositories/ledger_repository.dart';
import '../../../domain/ledger/services/asset_calculator.dart';
import 'chat_skill_plugin.dart';
import 'chat_tool_args.dart';

class AssetSkill implements ChatSkillPlugin {
  AssetSkill({required LedgerRepository repository}) : _repository = repository;

  final LedgerRepository _repository;

  @override
  ChatSkill get skill => ChatSkillCatalog.assets;

  @override
  List<ChatToolPlugin> get tools => [_QueryAssetsTool(_repository)];
}

class _QueryAssetsTool implements ChatToolPlugin {
  _QueryAssetsTool(this._repository);

  final LedgerRepository _repository;

  @override
  ChatToolSpec get spec => ChatToolSpec(
        name: 'query_assets',
        title: '查看资产',
        skillId: ChatSkillCatalog.assets.id,
        description: '计算各支付方式结余和总资产。数字由应用本地计算。',
        parameters: objectSchema(properties: const {}),
      );

  @override
  Future<ChatToolOutcome> execute(Map<String, dynamic> args) async {
    final accounts = await _repository.listAccounts();
    final transactions = await _repository.listTransactions();
    const calculator = AssetCalculator();
    final balances = calculator.balances(accounts: accounts, transactions: transactions);
    final result = ChatAssetResult(
      total: calculator.total(balances),
      items: [
        for (final item in balances) ChatAssetItem(account: item.account, balance: item.balance),
      ],
    );
    return ChatToolOutcome(
      assets: result,
      content: jsonEncode({
        'total': result.total.formatYuan(),
        'accounts': [
          for (final item in result.items)
            {'name': item.account.name, 'balance': item.balance.formatYuan()},
        ],
      }),
    );
  }
}
