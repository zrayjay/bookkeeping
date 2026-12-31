import '../entities/account.dart';

/// 转入账户列表里的一项：这个账户，以及它能不能选。
class TransferTarget {
  const TransferTarget({required this.account, required this.selectable});

  final Account account;

  /// 当前转出账户就是它自己，不能选作转入。
  final bool selectable;
}

/// 转账的两个账户不能是同一个（见 AGENT.md §5）。保存时应用层会校验；
/// 这里给编辑界面用：挑转入账户时，当前的转出账户留在原位但置灰，
/// 这样看得出「不能选的那个是因为它就是转出账户」，而不是账户丢了。
class TransferAccountPolicy {
  const TransferAccountPolicy();

  static const instance = TransferAccountPolicy();

  /// 转入账户列表：保持传入的顺序，转出账户也留在里面，只是标成不能选。
  /// [fromAccountId] 为空（还没选转出账户）时全部可选。
  List<TransferTarget> targets(
    List<Account> accounts, {
    required String? fromAccountId,
  }) {
    return [
      for (final account in accounts)
        TransferTarget(
          account: account,
          selectable: account.id != fromAccountId,
        ),
    ];
  }
}
