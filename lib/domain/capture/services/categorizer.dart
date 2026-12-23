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
    '烧腊': 'food',
    '饭店': 'food',
    '小吃': 'food',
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

  static const _hintMap = <String, String>{
    '餐饮': 'food',
    '美食': 'food',
    '外卖': 'food',
    '交通': 'transport',
    '出行': 'transport',
    '日用': 'daily',
    '购物': 'shopping',
    '居住': 'housing',
    '住房': 'housing',
    '医疗': 'medical',
    '娱乐': 'fun',
    '工资': 'salary',
  };

  Future<String> resolve({
    required String merchant,
    required TransactionType type,
    required List<Category> categories,
    String categoryHint = '',
  }) async {
    final pool = _pool(categories, type);
    final remembered = await _repository.findRememberedCategory(merchant);
    if (remembered != null && pool.any((item) => item.id == remembered)) {
      return remembered;
    }

    final hint = categoryHint.trim();
    if (hint.isNotEmpty) {
      final exact = pool.where((item) => item.id == hint || item.name == hint);
      if (exact.isNotEmpty) return exact.first.id;
      final contained = pool.where((item) => hint.contains(item.name)).toList()
        ..sort((a, b) => b.name.length.compareTo(a.name.length));
      if (contained.isNotEmpty) return contained.first.id;
      for (final entry in _hintMap.entries) {
        if (hint.contains(entry.key)) {
          final matched = pool.where((item) => item.id == entry.value);
          if (matched.isNotEmpty) return matched.first.id;
        }
      }
    }

    if (type != TransactionType.income) {
      for (final entry in _keywordMap.entries) {
        if (merchant.contains(entry.key)) {
          final matched = pool.where((item) => item.id == entry.value);
          if (matched.isNotEmpty) return matched.first.id;
        }
      }
    }

    final fallback = type == TransactionType.income ? 'income_other' : 'other';
    if (pool.any((item) => item.id == fallback)) return fallback;
    if (pool.isNotEmpty) return pool.first.id;
    return categories.first.id;
  }

  List<Category> _pool(List<Category> categories, TransactionType type) {
    final expected = type == TransactionType.income ? TransactionType.income : TransactionType.expense;
    return categories.where((item) => item.type == expected).toList();
  }
}
