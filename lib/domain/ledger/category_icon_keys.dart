const categoryIconGroups = <CategoryIconGroupKeys>[
  CategoryIconGroupKeys(title: '娱乐', keys: ['game', 'dice', 'music', 'movie', 'mic', 'ticket', 'party', 'ball', 'basketball', 'park', 'photo', 'boat_fun']),
  CategoryIconGroupKeys(title: '饮食', keys: ['restaurant', 'noodles', 'rice', 'breakfast', 'pizza', 'burger', 'chicken', 'hotpot', 'bbq', 'cake', 'icecream', 'fruit', 'coffee', 'tea', 'bar', 'grocery_food', 'bakery', 'fastfood', 'takeout', 'egg']),
  CategoryIconGroupKeys(title: '医疗', keys: ['hospital', 'medical', 'medicine', 'heart', 'monitor', 'vaccine', 'dental', 'psychology', 'accessible', 'healing']),
  CategoryIconGroupKeys(title: '学习', keys: ['school', 'book', 'story', 'science', 'calculate', 'language', 'piano', 'draw', 'graduate', 'library']),
  CategoryIconGroupKeys(title: '交通', keys: ['bus', 'subway', 'car', 'taxi', 'bike', 'motorcycle', 'flight', 'train', 'ship', 'gas', 'parking', 'charge', 'walk', 'highway', 'repair_car']),
  CategoryIconGroupKeys(title: '购物', keys: ['bag', 'cart', 'basket', 'clothes', 'diamond', 'watch', 'glasses', 'shoes', 'mall', 'gift', 'digital', 'phone', 'beauty', 'baby_shop', 'toy']),
  CategoryIconGroupKeys(title: '生活', keys: ['laundry', 'cut', 'clean', 'pets', 'wifi', 'phone_bill', 'water', 'electric', 'gas_home', 'express', 'hotel', 'travel']),
  CategoryIconGroupKeys(title: '个人', keys: ['person', 'favorite', 'redpack', 'card', 'insurance', 'donate', 'computer', 'sms', 'badge', 'face']),
  CategoryIconGroupKeys(title: '家居', keys: ['home', 'chair', 'kitchen', 'bath', 'bed', 'light', 'ac', 'washer', 'plant', 'key']),
  CategoryIconGroupKeys(title: '家庭', keys: ['family', 'stroller', 'child', 'elderly', 'cottage', 'pets_home', 'cake_home', 'school_home', 'house', 'volunteer']),
  CategoryIconGroupKeys(title: '健身', keys: ['fitness', 'run', 'yoga', 'pool', 'hike', 'bike_sport', 'sports', 'skate']),
  CategoryIconGroupKeys(title: '办公', keys: ['work', 'laptop', 'print', 'attach', 'business', 'meeting', 'mail', 'inventory', 'handshake']),
  CategoryIconGroupKeys(title: '收入', keys: ['salary', 'wallet', 'savings', 'bonus', 'refund_in', 'invest', 'parttime', 'hongbao_in', 'south_west', 'bank']),
  CategoryIconGroupKeys(title: '其他', keys: ['receipt', 'label', 'star', 'more', 'flag', 'crown', 'lantern', 'spark']),
];

class CategoryIconGroupKeys {
  const CategoryIconGroupKeys({required this.title, required this.keys});

  final String title;
  final List<String> keys;
}

final Set<String> knownCategoryIconKeys = {
  for (final group in categoryIconGroups) ...group.keys,
};

bool isKnownCategoryIcon(String key) => knownCategoryIconKeys.contains(key);

String firstCategoryIconKey() => categoryIconGroups.first.keys.first;

const categoryIconLabels = <String, String>{
  'game': '游戏',
  'dice': '桌游',
  'music': '音乐',
  'movie': '电影',
  'mic': '唱歌',
  'ticket': '票务',
  'party': '聚会',
  'ball': '球类',
  'basketball': '篮球',
  'park': '乐园',
  'photo': '摄影',
  'boat_fun': '出航',
  'restaurant': '餐饮',
  'noodles': '面食',
  'rice': '米饭',
  'breakfast': '早餐',
  'pizza': '披萨',
  'burger': '汉堡',
  'chicken': '套餐',
  'hotpot': '火锅',
  'bbq': '烧烤',
  'cake': '蛋糕',
  'icecream': '甜品',
  'fruit': '水果',
  'coffee': '咖啡',
  'tea': '饮品',
  'bar': '酒水',
  'grocery_food': '买菜',
  'bakery': '烘焙',
  'fastfood': '快餐',
  'takeout': '外卖',
  'egg': '蛋奶',
  'hospital': '医院',
  'medical': '医疗',
  'medicine': '药品',
  'heart': '健康',
  'monitor': '体检',
  'vaccine': '疫苗',
  'dental': '保健',
  'psychology': '心理',
  'accessible': '护理',
  'healing': '康复',
  'school': '学校',
  'book': '书籍',
  'story': '阅读',
  'science': '实验',
  'calculate': '课程',
  'language': '语言',
  'piano': '乐器',
  'draw': '绘画',
  'graduate': '考试',
  'library': '图书馆',
  'bus': '公交',
  'subway': '地铁',
  'car': '汽车',
  'taxi': '出租',
  'bike': '骑行',
  'motorcycle': '摩托',
  'flight': '飞机',
  'train': '火车',
  'ship': '轮船',
  'gas': '加油',
  'parking': '停车',
  'charge': '充电',
  'walk': '步行',
  'highway': '过路',
  'repair_car': '修车',
  'bag': '购物',
  'cart': '超市',
  'basket': '日用',
  'clothes': '服饰',
  'diamond': '饰品',
  'watch': '手表',
  'glasses': '眼镜',
  'shoes': '鞋靴',
  'mall': '商场',
  'gift': '礼物',
  'digital': '数码',
  'phone': '手机',
  'beauty': '美妆',
  'baby_shop': '母婴',
  'toy': '玩具',
  'laundry': '洗衣',
  'cut': '理发',
  'clean': '清洁',
  'pets': '宠物',
  'wifi': '宽带',
  'phone_bill': '话费',
  'water': '水费',
  'electric': '电费',
  'gas_home': '燃气',
  'express': '快递',
  'hotel': '酒店',
  'travel': '旅行',
  'person': '个人',
  'favorite': '人情',
  'redpack': '红包',
  'card': '卡费',
  'insurance': '保险',
  'donate': '捐赠',
  'computer': '电脑',
  'sms': '通讯',
  'badge': '证件',
  'face': '形象',
  'home': '住房',
  'chair': '家具',
  'kitchen': '厨电',
  'bath': '卫浴',
  'bed': '床品',
  'light': '照明',
  'ac': '空调',
  'washer': '家电',
  'plant': '绿植',
  'key': '房租',
  'family': '家庭',
  'stroller': '母婴',
  'child': '孩子',
  'elderly': '长辈',
  'cottage': '老家',
  'pets_home': '萌宠',
  'cake_home': '生日',
  'school_home': '上学',
  'house': '家宅',
  'volunteer': '亲属',
  'fitness': '健身',
  'run': '跑步',
  'yoga': '瑜伽',
  'pool': '游泳',
  'hike': '徒步',
  'bike_sport': '单车',
  'sports': '运动',
  'skate': '滑板',
  'work': '办公',
  'laptop': '电脑',
  'print': '打印',
  'attach': '文具',
  'business': '商务',
  'meeting': '会议',
  'mail': '邮寄',
  'inventory': '耗材',
  'handshake': '合作',
  'salary': '工资',
  'wallet': '钱包',
  'savings': '理财',
  'bonus': '奖金',
  'refund_in': '退回',
  'invest': '收益',
  'parttime': '兼职',
  'hongbao_in': '收礼',
  'south_west': '入账',
  'bank': '银行',
  'receipt': '账单',
  'label': '标签',
  'star': '常用',
  'more': '其他',
  'flag': '标记',
  'crown': '会员',
  'lantern': '节日',
  'spark': '特别',
};

String categoryIconLabel(String key) => categoryIconLabels[key] ?? key;

String? resolveCategoryIconKey(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final lowered = text.toLowerCase();
  if (isKnownCategoryIcon(lowered)) return lowered;
  final exact = [
    for (final entry in categoryIconLabels.entries)
      if (entry.value == text) entry.key,
  ];
  if (exact.length == 1) return exact.single;
  if (exact.length > 1) return null;
  final fuzzy = [
    for (final entry in categoryIconLabels.entries)
      if (text.contains(entry.value) ||
          entry.value.contains(text) ||
          lowered.contains(entry.key))
        entry.key,
  ];
  return fuzzy.length == 1 ? fuzzy.single : null;
}

bool isAmbiguousCategoryIcon(String raw) {
  final text = raw.trim();
  if (text.isEmpty || isKnownCategoryIcon(text) || isKnownCategoryIcon(text.toLowerCase())) {
    return false;
  }
  final exact = [
    for (final entry in categoryIconLabels.entries)
      if (entry.value == text) entry.key,
  ];
  if (exact.length > 1) return true;
  if (exact.length == 1) return false;
  final fuzzy = [
    for (final entry in categoryIconLabels.entries)
      if (text.contains(entry.value) ||
          entry.value.contains(text) ||
          text.toLowerCase().contains(entry.key))
        entry.key,
  ];
  return fuzzy.length > 1;
}

String defaultIconKeyForCategory(String? categoryId, {bool income = false}) {
  if (categoryId == null || categoryId.trim().isEmpty) {
    return firstCategoryIconKey();
  }
  switch (categoryId) {
    case 'food':
      return 'restaurant';
    case 'transport':
      return 'bus';
    case 'daily':
      return 'basket';
    case 'shopping':
      return 'bag';
    case 'housing':
      return 'home';
    case 'medical':
      return 'heart';
    case 'fun':
      return 'game';
    case 'salary':
      return 'salary';
    case 'income_other':
      return 'south_west';
    case 'other':
      return 'receipt';
    default:
      return income ? 'wallet' : 'label';
  }
}
