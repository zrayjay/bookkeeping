import 'package:flutter/material.dart';

import '../../domain/ledger/account_icon_keys.dart';
import '../../domain/ledger/entities/account.dart';
import 'account_brand_icon.dart';
import 'app_theme.dart';

class AccountIconOption {
  const AccountIconOption({
    required this.key,
    required this.icon,
    required this.label,
  });

  final String key;
  final IconData icon;
  final String label;
}

class AccountIconGroup {
  const AccountIconGroup({
    required this.title,
    required this.icons,
  });

  final String title;
  final List<AccountIconOption> icons;
}

const accountIconOptionGroups = <AccountIconGroup>[
  AccountIconGroup(
    title: '常用',
    icons: [
      AccountIconOption(key: 'wechat', icon: Icons.chat_rounded, label: '微信'),
      AccountIconOption(key: 'alipay', icon: Icons.account_balance_wallet_rounded, label: '支付宝'),
      AccountIconOption(key: 'cash', icon: Icons.payments_rounded, label: '现金'),
      AccountIconOption(key: 'wallet', icon: Icons.wallet_rounded, label: '钱包'),
      AccountIconOption(key: 'bank', icon: Icons.account_balance_rounded, label: '银行'),
      AccountIconOption(key: 'credit', icon: Icons.credit_card_rounded, label: '信用卡'),
      AccountIconOption(key: 'unionpay', icon: Icons.contactless_rounded, label: '云闪付'),
      AccountIconOption(key: 'qr', icon: Icons.qr_code_rounded, label: '扫码'),
    ],
  ),
  AccountIconGroup(
    title: '卡片',
    icons: [
      AccountIconOption(key: 'debit', icon: Icons.credit_score_rounded, label: '储蓄卡'),
      AccountIconOption(key: 'huabei', icon: Icons.shopping_bag_rounded, label: '花呗'),
      AccountIconOption(key: 'yuebao', icon: Icons.savings_rounded, label: '余额宝'),
      AccountIconOption(key: 'housing', icon: Icons.home_work_rounded, label: '公积金'),
      AccountIconOption(key: 'digital', icon: Icons.currency_yen_rounded, label: '数币'),
      AccountIconOption(key: 'apple', icon: Icons.phone_iphone_rounded, label: '手机支付'),
      AccountIconOption(key: 'coupon', icon: Icons.confirmation_number_rounded, label: '卡券'),
      AccountIconOption(key: 'gift', icon: Icons.card_giftcard_rounded, label: '礼品卡'),
    ],
  ),
  AccountIconGroup(
    title: '生活',
    icons: [
      AccountIconOption(key: 'campus', icon: Icons.school_rounded, label: '校园卡'),
      AccountIconOption(key: 'transit', icon: Icons.directions_bus_rounded, label: '交通卡'),
      AccountIconOption(key: 'meal', icon: Icons.restaurant_rounded, label: '饭卡'),
      AccountIconOption(key: 'store', icon: Icons.storefront_rounded, label: '购物卡'),
      AccountIconOption(key: 'phone', icon: Icons.smartphone_rounded, label: '话费'),
      AccountIconOption(key: 'company', icon: Icons.business_rounded, label: '对公'),
      AccountIconOption(key: 'family', icon: Icons.family_restroom_rounded, label: '家庭'),
      AccountIconOption(key: 'other', icon: Icons.more_horiz_rounded, label: '其他'),
    ],
  ),
];

final Map<String, AccountIconOption> accountIconByKey = {
  for (final group in accountIconOptionGroups)
    for (final icon in group.icons) icon.key: icon,
};

AccountIconOption accountIconOption(String key) {
  return accountIconByKey[key] ?? accountIconByKey['wallet']!;
}

AccountIconOption accountIconOptionFor(Account account) {
  return accountIconOption(
    resolvedAccountIconKey(
      iconKey: account.iconKey,
      accountId: account.id,
      name: account.name,
    ),
  );
}

String accountIconKeyOf(Account account) {
  return resolvedAccountIconKey(
    iconKey: account.iconKey,
    accountId: account.id,
    name: account.name,
  );
}

Widget accountIconGlyph(
  Account account, {
  double size = 20,
  Color? color,
}) {
  return accountIconGlyphForKey(
    accountIconKeyOf(account),
    size: size,
    color: color,
  );
}

Widget accountIconGlyphForKey(
  String key, {
  double size = 20,
  Color? color,
}) {
  if (isAccountBrandIcon(key)) {
    return AccountBrandMark(brand: key, size: size, color: color);
  }
  return Icon(accountIconOption(key).icon, size: size, color: color);
}

List<AccountIconGroup> accountIconGroupsForPicker() {
  return [
    for (final group in accountIconGroups)
      AccountIconGroup(
        title: group.title,
        icons: [
          for (final key in group.keys)
            if (accountIconByKey[key] != null) accountIconByKey[key]!,
        ],
      ),
  ];
}

class AccountIconBadge extends StatelessWidget {
  const AccountIconBadge({
    super.key,
    required this.account,
    this.size = 42,
    this.iconSize = 20,
  });

  final Account account;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(size * 0.33),
      ),
      child: Center(
        child: accountIconGlyph(account, size: iconSize, color: AppTheme.primary),
      ),
    );
  }
}
