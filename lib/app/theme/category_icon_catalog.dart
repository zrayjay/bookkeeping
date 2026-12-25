import 'package:flutter/material.dart';

import '../../domain/ledger/category_icon_keys.dart';

class CategoryIconOption {
  const CategoryIconOption({
    required this.key,
    required this.icon,
    required this.label,
  });

  final String key;
  final IconData icon;
  final String label;
}

class CategoryIconGroup {
  const CategoryIconGroup({
    required this.title,
    required this.icons,
  });

  final String title;
  final List<CategoryIconOption> icons;
}

const categoryIconOptionGroups = <CategoryIconGroup>[
  CategoryIconGroup(
    title: '娱乐',
    icons: [
      CategoryIconOption(key: 'game', icon: Icons.sports_esports_rounded, label: '游戏'),
      CategoryIconOption(key: 'dice', icon: Icons.casino_rounded, label: '桌游'),
      CategoryIconOption(key: 'music', icon: Icons.music_note_rounded, label: '音乐'),
      CategoryIconOption(key: 'movie', icon: Icons.movie_rounded, label: '电影'),
      CategoryIconOption(key: 'mic', icon: Icons.mic_rounded, label: '唱歌'),
      CategoryIconOption(key: 'ticket', icon: Icons.confirmation_number_rounded, label: '票务'),
      CategoryIconOption(key: 'party', icon: Icons.celebration_rounded, label: '聚会'),
      CategoryIconOption(key: 'ball', icon: Icons.sports_soccer_rounded, label: '球类'),
      CategoryIconOption(key: 'basketball', icon: Icons.sports_basketball_rounded, label: '篮球'),
      CategoryIconOption(key: 'park', icon: Icons.attractions_rounded, label: '乐园'),
      CategoryIconOption(key: 'photo', icon: Icons.photo_camera_rounded, label: '摄影'),
      CategoryIconOption(key: 'boat_fun', icon: Icons.sailing_rounded, label: '出航'),
    ],
  ),
  CategoryIconGroup(
    title: '饮食',
    icons: [
      CategoryIconOption(key: 'restaurant', icon: Icons.restaurant_rounded, label: '餐饮'),
      CategoryIconOption(key: 'noodles', icon: Icons.ramen_dining_rounded, label: '面食'),
      CategoryIconOption(key: 'rice', icon: Icons.rice_bowl_rounded, label: '米饭'),
      CategoryIconOption(key: 'breakfast', icon: Icons.free_breakfast_rounded, label: '早餐'),
      CategoryIconOption(key: 'pizza', icon: Icons.local_pizza_rounded, label: '披萨'),
      CategoryIconOption(key: 'burger', icon: Icons.lunch_dining_rounded, label: '汉堡'),
      CategoryIconOption(key: 'chicken', icon: Icons.set_meal_rounded, label: '套餐'),
      CategoryIconOption(key: 'hotpot', icon: Icons.soup_kitchen_rounded, label: '火锅'),
      CategoryIconOption(key: 'bbq', icon: Icons.outdoor_grill_rounded, label: '烧烤'),
      CategoryIconOption(key: 'cake', icon: Icons.cake_rounded, label: '蛋糕'),
      CategoryIconOption(key: 'icecream', icon: Icons.icecream_rounded, label: '甜品'),
      CategoryIconOption(key: 'fruit', icon: Icons.apple, label: '水果'),
      CategoryIconOption(key: 'coffee', icon: Icons.local_cafe_rounded, label: '咖啡'),
      CategoryIconOption(key: 'tea', icon: Icons.emoji_food_beverage_rounded, label: '饮品'),
      CategoryIconOption(key: 'bar', icon: Icons.local_bar_rounded, label: '酒水'),
      CategoryIconOption(key: 'grocery_food', icon: Icons.local_grocery_store_rounded, label: '买菜'),
      CategoryIconOption(key: 'bakery', icon: Icons.bakery_dining_rounded, label: '烘焙'),
      CategoryIconOption(key: 'fastfood', icon: Icons.fastfood_rounded, label: '快餐'),
      CategoryIconOption(key: 'takeout', icon: Icons.takeout_dining_rounded, label: '外卖'),
      CategoryIconOption(key: 'egg', icon: Icons.egg_rounded, label: '蛋奶'),
    ],
  ),
  CategoryIconGroup(
    title: '医疗',
    icons: [
      CategoryIconOption(key: 'hospital', icon: Icons.local_hospital_rounded, label: '医院'),
      CategoryIconOption(key: 'medical', icon: Icons.medical_services_rounded, label: '医疗'),
      CategoryIconOption(key: 'medicine', icon: Icons.medication_rounded, label: '药品'),
      CategoryIconOption(key: 'heart', icon: Icons.favorite_rounded, label: '健康'),
      CategoryIconOption(key: 'monitor', icon: Icons.monitor_heart_rounded, label: '体检'),
      CategoryIconOption(key: 'vaccine', icon: Icons.vaccines_rounded, label: '疫苗'),
      CategoryIconOption(key: 'dental', icon: Icons.health_and_safety_rounded, label: '保健'),
      CategoryIconOption(key: 'psychology', icon: Icons.psychology_rounded, label: '心理'),
      CategoryIconOption(key: 'accessible', icon: Icons.accessible_rounded, label: '护理'),
      CategoryIconOption(key: 'healing', icon: Icons.healing_rounded, label: '康复'),
    ],
  ),
  CategoryIconGroup(
    title: '学习',
    icons: [
      CategoryIconOption(key: 'school', icon: Icons.school_rounded, label: '学校'),
      CategoryIconOption(key: 'book', icon: Icons.menu_book_rounded, label: '书籍'),
      CategoryIconOption(key: 'story', icon: Icons.auto_stories_rounded, label: '阅读'),
      CategoryIconOption(key: 'science', icon: Icons.science_rounded, label: '实验'),
      CategoryIconOption(key: 'calculate', icon: Icons.calculate_rounded, label: '课程'),
      CategoryIconOption(key: 'language', icon: Icons.translate_rounded, label: '语言'),
      CategoryIconOption(key: 'piano', icon: Icons.piano_rounded, label: '乐器'),
      CategoryIconOption(key: 'draw', icon: Icons.brush_rounded, label: '绘画'),
      CategoryIconOption(key: 'graduate', icon: Icons.workspace_premium_rounded, label: '考试'),
      CategoryIconOption(key: 'library', icon: Icons.local_library_rounded, label: '图书馆'),
    ],
  ),
  CategoryIconGroup(
    title: '交通',
    icons: [
      CategoryIconOption(key: 'bus', icon: Icons.directions_bus_rounded, label: '公交'),
      CategoryIconOption(key: 'subway', icon: Icons.directions_subway_rounded, label: '地铁'),
      CategoryIconOption(key: 'car', icon: Icons.directions_car_rounded, label: '汽车'),
      CategoryIconOption(key: 'taxi', icon: Icons.local_taxi_rounded, label: '出租'),
      CategoryIconOption(key: 'bike', icon: Icons.pedal_bike_rounded, label: '骑行'),
      CategoryIconOption(key: 'motorcycle', icon: Icons.two_wheeler_rounded, label: '摩托'),
      CategoryIconOption(key: 'flight', icon: Icons.flight_rounded, label: '飞机'),
      CategoryIconOption(key: 'train', icon: Icons.train_rounded, label: '火车'),
      CategoryIconOption(key: 'ship', icon: Icons.directions_boat_rounded, label: '轮船'),
      CategoryIconOption(key: 'gas', icon: Icons.local_gas_station_rounded, label: '加油'),
      CategoryIconOption(key: 'parking', icon: Icons.local_parking_rounded, label: '停车'),
      CategoryIconOption(key: 'charge', icon: Icons.ev_station_rounded, label: '充电'),
      CategoryIconOption(key: 'walk', icon: Icons.directions_walk_rounded, label: '步行'),
      CategoryIconOption(key: 'highway', icon: Icons.add_road_rounded, label: '过路'),
      CategoryIconOption(key: 'repair_car', icon: Icons.car_repair_rounded, label: '修车'),
    ],
  ),
  CategoryIconGroup(
    title: '购物',
    icons: [
      CategoryIconOption(key: 'bag', icon: Icons.shopping_bag_rounded, label: '购物'),
      CategoryIconOption(key: 'cart', icon: Icons.shopping_cart_rounded, label: '超市'),
      CategoryIconOption(key: 'basket', icon: Icons.shopping_basket_rounded, label: '日用'),
      CategoryIconOption(key: 'clothes', icon: Icons.checkroom_rounded, label: '服饰'),
      CategoryIconOption(key: 'diamond', icon: Icons.diamond_rounded, label: '饰品'),
      CategoryIconOption(key: 'watch', icon: Icons.watch_rounded, label: '手表'),
      CategoryIconOption(key: 'glasses', icon: Icons.visibility_rounded, label: '眼镜'),
      CategoryIconOption(key: 'shoes', icon: Icons.ice_skating_rounded, label: '鞋靴'),
      CategoryIconOption(key: 'mall', icon: Icons.storefront_rounded, label: '商场'),
      CategoryIconOption(key: 'gift', icon: Icons.card_giftcard_rounded, label: '礼物'),
      CategoryIconOption(key: 'digital', icon: Icons.devices_rounded, label: '数码'),
      CategoryIconOption(key: 'phone', icon: Icons.phone_iphone_rounded, label: '手机'),
      CategoryIconOption(key: 'beauty', icon: Icons.spa_rounded, label: '美妆'),
      CategoryIconOption(key: 'baby_shop', icon: Icons.child_friendly_rounded, label: '母婴'),
      CategoryIconOption(key: 'toy', icon: Icons.toys_rounded, label: '玩具'),
    ],
  ),
  CategoryIconGroup(
    title: '生活',
    icons: [
      CategoryIconOption(key: 'laundry', icon: Icons.local_laundry_service_rounded, label: '洗衣'),
      CategoryIconOption(key: 'cut', icon: Icons.content_cut_rounded, label: '理发'),
      CategoryIconOption(key: 'clean', icon: Icons.cleaning_services_rounded, label: '清洁'),
      CategoryIconOption(key: 'pets', icon: Icons.pets_rounded, label: '宠物'),
      CategoryIconOption(key: 'wifi', icon: Icons.wifi_rounded, label: '宽带'),
      CategoryIconOption(key: 'phone_bill', icon: Icons.phone_android_rounded, label: '话费'),
      CategoryIconOption(key: 'water', icon: Icons.water_drop_rounded, label: '水费'),
      CategoryIconOption(key: 'electric', icon: Icons.bolt_rounded, label: '电费'),
      CategoryIconOption(key: 'gas_home', icon: Icons.local_fire_department_rounded, label: '燃气'),
      CategoryIconOption(key: 'express', icon: Icons.local_shipping_rounded, label: '快递'),
      CategoryIconOption(key: 'hotel', icon: Icons.hotel_rounded, label: '酒店'),
      CategoryIconOption(key: 'travel', icon: Icons.luggage_rounded, label: '旅行'),
    ],
  ),
  CategoryIconGroup(
    title: '个人',
    icons: [
      CategoryIconOption(key: 'person', icon: Icons.person_rounded, label: '个人'),
      CategoryIconOption(key: 'favorite', icon: Icons.favorite_border_rounded, label: '人情'),
      CategoryIconOption(key: 'redpack', icon: Icons.redeem_rounded, label: '红包'),
      CategoryIconOption(key: 'card', icon: Icons.credit_card_rounded, label: '卡费'),
      CategoryIconOption(key: 'insurance', icon: Icons.health_and_safety_outlined, label: '保险'),
      CategoryIconOption(key: 'donate', icon: Icons.volunteer_activism_rounded, label: '捐赠'),
      CategoryIconOption(key: 'computer', icon: Icons.computer_rounded, label: '电脑'),
      CategoryIconOption(key: 'sms', icon: Icons.sms_rounded, label: '通讯'),
      CategoryIconOption(key: 'badge', icon: Icons.badge_rounded, label: '证件'),
      CategoryIconOption(key: 'face', icon: Icons.face_rounded, label: '形象'),
    ],
  ),
  CategoryIconGroup(
    title: '家居',
    icons: [
      CategoryIconOption(key: 'home', icon: Icons.home_rounded, label: '住房'),
      CategoryIconOption(key: 'chair', icon: Icons.chair_rounded, label: '家具'),
      CategoryIconOption(key: 'kitchen', icon: Icons.kitchen_rounded, label: '厨电'),
      CategoryIconOption(key: 'bath', icon: Icons.bathtub_rounded, label: '卫浴'),
      CategoryIconOption(key: 'bed', icon: Icons.bed_rounded, label: '床品'),
      CategoryIconOption(key: 'light', icon: Icons.lightbulb_rounded, label: '照明'),
      CategoryIconOption(key: 'ac', icon: Icons.ac_unit_rounded, label: '空调'),
      CategoryIconOption(key: 'washer', icon: Icons.local_laundry_service_outlined, label: '家电'),
      CategoryIconOption(key: 'plant', icon: Icons.yard_rounded, label: '绿植'),
      CategoryIconOption(key: 'key', icon: Icons.vpn_key_rounded, label: '房租'),
    ],
  ),
  CategoryIconGroup(
    title: '家庭',
    icons: [
      CategoryIconOption(key: 'family', icon: Icons.family_restroom_rounded, label: '家庭'),
      CategoryIconOption(key: 'stroller', icon: Icons.stroller_rounded, label: '母婴'),
      CategoryIconOption(key: 'child', icon: Icons.child_care_rounded, label: '孩子'),
      CategoryIconOption(key: 'elderly', icon: Icons.elderly_rounded, label: '长辈'),
      CategoryIconOption(key: 'cottage', icon: Icons.cottage_rounded, label: '老家'),
      CategoryIconOption(key: 'pets_home', icon: Icons.cruelty_free_rounded, label: '萌宠'),
      CategoryIconOption(key: 'cake_home', icon: Icons.cake_outlined, label: '生日'),
      CategoryIconOption(key: 'school_home', icon: Icons.backpack_rounded, label: '上学'),
      CategoryIconOption(key: 'house', icon: Icons.house_rounded, label: '家宅'),
      CategoryIconOption(key: 'volunteer', icon: Icons.diversity_1_rounded, label: '亲属'),
    ],
  ),
  CategoryIconGroup(
    title: '健身',
    icons: [
      CategoryIconOption(key: 'fitness', icon: Icons.fitness_center_rounded, label: '健身'),
      CategoryIconOption(key: 'run', icon: Icons.directions_run_rounded, label: '跑步'),
      CategoryIconOption(key: 'yoga', icon: Icons.self_improvement_rounded, label: '瑜伽'),
      CategoryIconOption(key: 'pool', icon: Icons.pool_rounded, label: '游泳'),
      CategoryIconOption(key: 'hike', icon: Icons.hiking_rounded, label: '徒步'),
      CategoryIconOption(key: 'bike_sport', icon: Icons.directions_bike_rounded, label: '单车'),
      CategoryIconOption(key: 'sports', icon: Icons.sports_rounded, label: '运动'),
      CategoryIconOption(key: 'skate', icon: Icons.skateboarding_rounded, label: '滑板'),
    ],
  ),
  CategoryIconGroup(
    title: '办公',
    icons: [
      CategoryIconOption(key: 'work', icon: Icons.work_rounded, label: '办公'),
      CategoryIconOption(key: 'laptop', icon: Icons.laptop_rounded, label: '电脑'),
      CategoryIconOption(key: 'print', icon: Icons.print_rounded, label: '打印'),
      CategoryIconOption(key: 'attach', icon: Icons.attach_file_rounded, label: '文具'),
      CategoryIconOption(key: 'business', icon: Icons.business_center_rounded, label: '商务'),
      CategoryIconOption(key: 'meeting', icon: Icons.groups_rounded, label: '会议'),
      CategoryIconOption(key: 'mail', icon: Icons.mail_rounded, label: '邮寄'),
      CategoryIconOption(key: 'inventory', icon: Icons.inventory_2_rounded, label: '耗材'),
      CategoryIconOption(key: 'handshake', icon: Icons.handshake_rounded, label: '合作'),
    ],
  ),
  CategoryIconGroup(
    title: '收入',
    icons: [
      CategoryIconOption(key: 'salary', icon: Icons.payments_rounded, label: '工资'),
      CategoryIconOption(key: 'wallet', icon: Icons.account_balance_wallet_rounded, label: '钱包'),
      CategoryIconOption(key: 'savings', icon: Icons.savings_rounded, label: '理财'),
      CategoryIconOption(key: 'bonus', icon: Icons.emoji_events_rounded, label: '奖金'),
      CategoryIconOption(key: 'refund_in', icon: Icons.replay_rounded, label: '退回'),
      CategoryIconOption(key: 'invest', icon: Icons.trending_up_rounded, label: '收益'),
      CategoryIconOption(key: 'parttime', icon: Icons.work_history_rounded, label: '兼职'),
      CategoryIconOption(key: 'hongbao_in', icon: Icons.card_giftcard_outlined, label: '收礼'),
      CategoryIconOption(key: 'south_west', icon: Icons.south_west_rounded, label: '入账'),
      CategoryIconOption(key: 'bank', icon: Icons.account_balance_rounded, label: '银行'),
    ],
  ),
  CategoryIconGroup(
    title: '其他',
    icons: [
      CategoryIconOption(key: 'receipt', icon: Icons.receipt_long_rounded, label: '账单'),
      CategoryIconOption(key: 'label', icon: Icons.label_rounded, label: '标签'),
      CategoryIconOption(key: 'star', icon: Icons.star_rounded, label: '常用'),
      CategoryIconOption(key: 'more', icon: Icons.more_horiz_rounded, label: '其他'),
      CategoryIconOption(key: 'flag', icon: Icons.flag_rounded, label: '标记'),
      CategoryIconOption(key: 'crown', icon: Icons.workspace_premium_outlined, label: '会员'),
      CategoryIconOption(key: 'lantern', icon: Icons.light_rounded, label: '节日'),
      CategoryIconOption(key: 'spark', icon: Icons.auto_awesome_rounded, label: '特别'),
    ],
  ),
];

final Map<String, CategoryIconOption> categoryIconByKey = {
  for (final group in categoryIconOptionGroups)
    for (final icon in group.icons) icon.key: icon,
};

CategoryIconOption categoryIconOption(String key) {
  return categoryIconByKey[key] ?? categoryIconByKey['label']!;
}

List<CategoryIconGroup> categoryIconGroupsForPicker() {
  return [
    for (final group in categoryIconGroups)
      CategoryIconGroup(
        title: group.title,
        icons: [
          for (final key in group.keys)
            if (categoryIconByKey[key] != null) categoryIconByKey[key]!,
        ],
      ),
  ];
}
