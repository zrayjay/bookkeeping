import '../../domain/ledger/entities/recurring_rule.dart';
import '../../domain/ledger/repositories/recurring_rule_repository.dart';

class InMemoryRecurringRuleRepository implements RecurringRuleRepository {
  final Map<String, RecurringRule> _rules = {};

  @override
  Future<List<RecurringRule>> list() async {
    final items = _rules.values.toList()
      ..sort((a, b) {
        final due = a.nextDueAt.compareTo(b.nextDueAt);
        if (due != 0) return due;
        return a.createdAt.compareTo(b.createdAt);
      });
    return items;
  }

  @override
  Future<RecurringRule?> find(String id) async => _rules[id];

  @override
  Future<void> save(RecurringRule rule) async {
    _rules[rule.id] = rule;
  }

  @override
  Future<void> delete(String id) async {
    _rules.remove(id);
  }

  @override
  Future<void> replaceAll(List<RecurringRule> rules) async {
    _rules
      ..clear()
      ..addEntries(rules.map((item) => MapEntry(item.id, item)));
  }

  @override
  Future<void> reassignAccount(String fromId, String toId) async {
    for (final rule in _rules.values.toList()) {
      _rules[rule.id] = rule.copyWith(
        accountId: rule.accountId == fromId ? toId : rule.accountId,
        counterAccountId: rule.counterAccountId == fromId ? toId : rule.counterAccountId,
      );
    }
  }

  @override
  Future<void> reassignCategory(String fromId, String toId) async {
    for (final rule in _rules.values.toList()) {
      if (rule.categoryId == fromId) {
        _rules[rule.id] = rule.copyWith(categoryId: toId);
      }
    }
  }
}
