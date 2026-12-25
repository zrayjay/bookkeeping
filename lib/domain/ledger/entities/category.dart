import 'ledger_enums.dart';

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.sortOrder,
    this.iconKey = '',
  });

  final String id;
  final String name;
  final TransactionType type;
  final int sortOrder;
  final String iconKey;
}
