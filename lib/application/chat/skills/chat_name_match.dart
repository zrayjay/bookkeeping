import '../../../domain/ledger/entities/account.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_enums.dart';

Account? matchAccountByName(List<Account> accounts, String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  for (final account in accounts) {
    if (account.name == text || account.id == text) return account;
  }
  for (final account in accounts) {
    if (text.contains(account.name) || account.name.contains(text)) return account;
  }
  return null;
}

Category? matchCategoryByName(
  List<Category> categories,
  String raw, {
  TransactionType? type,
}) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final scoped = [
    for (final category in categories)
      if (type == null || category.type == type) category,
  ];
  for (final category in scoped) {
    if (category.name == text || category.id == text) return category;
  }
  for (final category in scoped) {
    if (text.contains(category.name) || category.name.contains(text)) return category;
  }
  return null;
}
