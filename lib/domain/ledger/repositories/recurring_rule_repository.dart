import '../entities/recurring_rule.dart';

abstract class RecurringRuleRepository {
  Future<List<RecurringRule>> list();
  Future<RecurringRule?> find(String id);
  Future<void> save(RecurringRule rule);
  Future<void> delete(String id);
  Future<void> replaceAll(List<RecurringRule> rules);
  Future<void> reassignAccount(String fromId, String toId);
  Future<void> reassignCategory(String fromId, String toId);
}
