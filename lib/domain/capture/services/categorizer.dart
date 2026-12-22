import '../../ledger/entities/category.dart';
import '../../ledger/entities/ledger_enums.dart';
import '../../ledger/repositories/ledger_repository.dart';

class Categorizer {
  const Categorizer(this._repository);

  final LedgerRepository _repository;

  static const _keywordMap = <String, String>{
    '瑞幸': 'food',
    '美团': 'food',
    '饿了么': 'food',
    '肯德基': 'food',
    '麦当劳': 'food',
    '星巴克': 'food',
    '食堂': 'food',
    '餐厅': 'food',
    '外卖': 'food',
    '滴滴': 'transport',
    '地铁': 'transport',
    '公交': 'transport',
    '铁路': 'transport',
    '加油': 'transport',
    '盒马': 'daily',
    '超市': 'daily',
    '便利': 'daily',
    '京东': 'shopping',
    '淘宝': 'shopping',
    '拼多多': 'shopping',
    '医院': 'medical',
    '药店': 'medical',
    '电影': 'fun',
    '游戏': 'fun',
  };

  Future<String> resolve({
    required String merchant,
    required TransactionType type,
    required List<Category> categories,
  }) async {
    final remembered = await _repository.findRememberedCategory(merchant);
    if (remembered != null) {
      return remembered;
    }

    final fallback = type == TransactionType.income ? 'income_other' : 'other';
    for (final entry in _keywordMap.entries) {
      if (merchant.contains(entry.key)) {
        final matched = categories.where((item) => item.id == entry.value);
        if (matched.isNotEmpty) {
          return matched.first.id;
        }
      }
    }
    return categories.any((item) => item.id == fallback) ? fallback : categories.first.id;
  }
}
