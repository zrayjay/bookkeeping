import '../../../core/error/app_failure.dart';
import '../entities/transaction_query.dart';

class TransactionQueryValidator {
  const TransactionQueryValidator();

  AppFailure? validate(TransactionQuery query, DateTime now) {
    if ((query.minFen != null && query.minFen! < 0) ||
        (query.maxFen != null && query.maxFen! < 0)) {
      return const AppFailure(FailureCode.invalidEntry, '金额不能为负数');
    }
    if (query.minFen != null && query.maxFen != null && query.minFen! > query.maxFen!) {
      return const AppFailure(FailureCode.invalidEntry, '最低金额不能大于最高金额');
    }
    // 日期没有下限：补录以前某年的账是允许的，只限制不能超过今天（本月）。
    if (query.timeScope == TransactionTimeScope.month) {
      final month = query.month ?? DateTime(now.year, now.month);
      final start = DateTime(month.year, month.month, 1);
      final current = DateTime(now.year, now.month, 1);
      if (start.isAfter(current)) {
        return const AppFailure(FailureCode.invalidEntry, '月份不能超过当前月');
      }
      return null;
    }
    if (query.timeScope != TransactionTimeScope.custom) return null;
    final today = DateTime(now.year, now.month, now.day);
    final from = query.from == null
        ? null
        : DateTime(query.from!.year, query.from!.month, query.from!.day);
    final to = query.to == null ? today : DateTime(query.to!.year, query.to!.month, query.to!.day);
    if (from != null && from.isAfter(to)) {
      return const AppFailure(FailureCode.invalidEntry, '开始日期不能晚于结束日期');
    }
    if (to.isAfter(today)) {
      return const AppFailure(FailureCode.invalidEntry, '结束日期不能超过今天');
    }
    return null;
  }
}
