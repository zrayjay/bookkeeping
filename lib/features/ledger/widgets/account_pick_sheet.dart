import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/app_overlays.dart';
import '../../../domain/ledger/entities/account.dart';

class AccountPickSheet extends StatefulWidget {
  const AccountPickSheet({super.key, required this.accounts});

  final List<Account> accounts;

  @override
  State<AccountPickSheet> createState() => _AccountPickSheetState();
}

class _AccountPickSheetState extends State<AccountPickSheet> {
  String? _accountId;

  @override
  Widget build(BuildContext context) {
    final accounts = [...widget.accounts]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return AppSheetScaffold(
      title: '选择支付方式',
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _accountId == null
              ? null
              : () {
                  final account = accounts.firstWhere((item) => item.id == _accountId);
                  Navigator.of(context).pop(account);
                },
          child: const Text('下一步'),
        ),
      ),
      child: Column(
        children: [
          for (final account in accounts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(account.name),
              trailing: _accountId == account.id
                  ? const Icon(Icons.check_rounded, color: AppTheme.primary)
                  : null,
              onTap: () => setState(() => _accountId = account.id),
            ),
        ],
      ),
    );
  }
}
