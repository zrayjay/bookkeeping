import 'package:bookkeeping/domain/ledger/entities/account.dart';
import 'package:bookkeeping/domain/ledger/services/transfer_account_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const accounts = [
    Account(id: 'wechat', name: '微信', sortOrder: 1),
    Account(id: 'alipay', name: '支付宝', sortOrder: 2),
    Account(id: 'cash', name: '现金', sortOrder: 3),
  ];

  List<String> ids(List<TransferTarget> targets) =>
      targets.map((target) => target.account.id).toList();
  List<String> blocked(List<TransferTarget> targets) => targets
      .where((target) => !target.selectable)
      .map((target) => target.account.id)
      .toList();

  test(
    'the account transferred from stays in the list but cannot be picked',
    () {
      final targets = const TransferAccountPolicy().targets(
        accounts,
        fromAccountId: 'alipay',
      );

      expect(ids(targets), ['wechat', 'alipay', 'cash']);
      expect(blocked(targets), ['alipay']);
    },
  );

  test('targets keep the account order and do not change the input', () {
    final source = [...accounts];
    final targets = const TransferAccountPolicy().targets(
      source,
      fromAccountId: 'wechat',
    );

    expect(ids(targets), ['wechat', 'alipay', 'cash']);
    expect(blocked(targets), ['wechat']);
    expect(source, hasLength(3));
  });

  test('without an account transferred from, every account can be picked', () {
    final targets = const TransferAccountPolicy().targets(
      accounts,
      fromAccountId: null,
    );

    expect(ids(targets), ['wechat', 'alipay', 'cash']);
    expect(blocked(targets), isEmpty);
  });

  test('a from account that is no longer in the list blocks nothing', () {
    final targets = const TransferAccountPolicy().targets(
      accounts,
      fromAccountId: 'deleted-id',
    );

    expect(ids(targets), ['wechat', 'alipay', 'cash']);
    expect(blocked(targets), isEmpty);
  });

  test('each target carries its own account', () {
    final targets = const TransferAccountPolicy().targets(
      accounts,
      fromAccountId: 'cash',
    );

    expect(targets.map((target) => target.account.name), ['微信', '支付宝', '现金']);
  });
}
