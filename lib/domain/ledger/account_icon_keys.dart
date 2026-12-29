const accountIconGroups = <AccountIconGroupKeys>[
  AccountIconGroupKeys(
    title: '常用',
    keys: ['wechat', 'alipay', 'cash', 'wallet', 'bank', 'credit', 'unionpay', 'qr'],
  ),
  AccountIconGroupKeys(
    title: '卡片',
    keys: ['debit', 'huabei', 'yuebao', 'housing', 'digital', 'apple', 'coupon', 'gift'],
  ),
  AccountIconGroupKeys(
    title: '生活',
    keys: ['campus', 'transit', 'meal', 'store', 'phone', 'company', 'family', 'other'],
  ),
];

class AccountIconGroupKeys {
  const AccountIconGroupKeys({required this.title, required this.keys});

  final String title;
  final List<String> keys;
}

final Set<String> knownAccountIconKeys = {
  for (final group in accountIconGroups) ...group.keys,
};

bool isKnownAccountIcon(String key) => knownAccountIconKeys.contains(key);

String firstAccountIconKey() => accountIconGroups.first.keys.first;

const accountIconLabels = <String, String>{
  'wechat': '微信',
  'alipay': '支付宝',
  'cash': '现金',
  'wallet': '钱包',
  'bank': '银行',
  'credit': '信用卡',
  'unionpay': '云闪付',
  'qr': '扫码',
  'debit': '储蓄卡',
  'huabei': '花呗',
  'yuebao': '余额宝',
  'housing': '公积金',
  'digital': '数币',
  'apple': '手机支付',
  'coupon': '卡券',
  'gift': '礼品卡',
  'campus': '校园卡',
  'transit': '交通卡',
  'meal': '饭卡',
  'store': '购物卡',
  'phone': '话费',
  'company': '对公',
  'family': '家庭',
  'other': '其他',
};

String accountIconLabel(String key) => accountIconLabels[key] ?? key;

String? resolveAccountIconKey(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final lowered = text.toLowerCase();
  if (isKnownAccountIcon(lowered)) return lowered;
  final exact = [
    for (final entry in accountIconLabels.entries)
      if (entry.value == text) entry.key,
  ];
  if (exact.length == 1) return exact.single;
  if (exact.length > 1) return null;
  final fuzzy = [
    for (final entry in accountIconLabels.entries)
      if (text.contains(entry.value) ||
          entry.value.contains(text) ||
          lowered.contains(entry.key))
        entry.key,
  ];
  return fuzzy.length == 1 ? fuzzy.single : null;
}

String defaultIconKeyForAccount(String? accountId, {String name = ''}) {
  switch (accountId) {
    case 'wechat':
      return 'wechat';
    case 'alipay':
      return 'alipay';
    case 'cash':
      return 'cash';
    case 'bank':
      return 'bank';
  }
  return inferAccountIconKey(name) ?? 'wallet';
}

String? inferAccountIconKey(String name) {
  final text = name.trim();
  if (text.isEmpty) return null;
  final lowered = text.toLowerCase();
  const aliases = <String, String>{
    '花呗': 'huabei',
    '余额宝': 'yuebao',
    '公积金': 'housing',
    '信用卡': 'credit',
    '贷记卡': 'credit',
    '储蓄卡': 'debit',
    '借记卡': 'debit',
    '云闪付': 'unionpay',
    '银联': 'unionpay',
    '数字人民币': 'digital',
    '数币': 'digital',
    'apple pay': 'apple',
    '苹果支付': 'apple',
    '校园卡': 'campus',
    '饭卡': 'meal',
    '交通卡': 'transit',
    '公交卡': 'transit',
    '地铁卡': 'transit',
    '微信': 'wechat',
    '零钱': 'wechat',
    'wechat': 'wechat',
    '支付宝': 'alipay',
    'alipay': 'alipay',
    '现金': 'cash',
    '银行卡': 'bank',
    '银行': 'bank',
    '钱包': 'wallet',
    '购物卡': 'store',
    '会员卡': 'gift',
    '礼品卡': 'gift',
    '话费': 'phone',
    '对公': 'company',
  };
  for (final entry in aliases.entries) {
    if (text.contains(entry.key) || lowered.contains(entry.key)) {
      return entry.value;
    }
  }
  return resolveAccountIconKey(text);
}

String resolvedAccountIconKey({
  required String iconKey,
  String? accountId,
  String name = '',
}) {
  final current = iconKey.trim();
  if (isKnownAccountIcon(current)) return current;
  return defaultIconKeyForAccount(accountId, name: name);
}
