import 'package:flutter/material.dart';

import '../../domain/ledger/entities/account.dart';
import '../theme/account_icon_catalog.dart';
import '../theme/app_theme.dart';

/// 选账户用的小标签（支付方式、转入方式）。
///
/// [blocked] 为 true 时置灰、点不动，用来表示「这个账户就是当前的转出账户，
/// 不能转给自己」。留在原位而不是直接不列，看得出少选的原因。
class AccountChoiceChip extends StatelessWidget {
  const AccountChoiceChip({
    super.key,
    required this.account,
    required this.selected,
    required this.onSelected,
    this.blocked = false,
  });

  final Account account;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: accountIconGlyph(
        account,
        size: 18,
        color: blocked ? AppTheme.muted : null,
      ),
      label: Text(account.name),
      selected: selected,
      onSelected: blocked ? null : onSelected,
      labelStyle: blocked ? const TextStyle(color: AppTheme.muted) : null,
    );
  }
}
