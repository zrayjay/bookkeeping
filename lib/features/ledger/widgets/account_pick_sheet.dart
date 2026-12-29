import 'package:flutter/material.dart';

import '../../../app/theme/account_icon_catalog.dart';
import '../../../app/widgets/app_overlays.dart';
import '../../../domain/ledger/entities/account.dart';

class AccountPickSheet extends StatelessWidget {
  const AccountPickSheet({super.key, required this.accounts});

  final List<Account> accounts;

  @override
  Widget build(BuildContext context) {
    final items = [...accounts]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return AppSheetScaffold(
      title: '选择支付方式',
      scrollable: true,
      child: Column(
        children: [
          for (final account in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AccountIconBadge(account: account, size: 36, iconSize: 18),
              title: Text(account.name),
              onTap: () => Navigator.of(context).pop(account),
            ),
        ],
      ),
    );
  }
}
