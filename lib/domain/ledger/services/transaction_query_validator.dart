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
    if (query.timeScope == TransactionTimeScope.month) {
      final month = query.month ?? DateTime(now.year, now.month);
      final start = DateTime(month.year, month.month, 1);
      final earliest = DateTime(transactionQueryEarliest, 1, 1);
      final current = DateTime(now.year, now.month, 1);
      if (start.isBefore(earliest) || start.isAfter(current)) {
        return const AppFailure(FailureCode.invalidEntry, '日期只能选 2020 年到今天');
      }
      return null;
    }
    if (query.timeScope != TransactionTimeScope.custom) return null;
    final earliest = DateTime(transactionQueryEarliest, 1, 1);
    final today = DateTime(now.year, now.month, now.day);
    final from = query.from == null
        ? earliest
        : DateTime(query.from!.year, query.from!.month, query.from!.day);
    final to = query.to == null ? today : DateTime(query.to!.year, query.to!.month, query.to!.day);
    if (from.isAfter(to)) {
      return const AppFailure(FailureCode.invalidEntry, '开始日期不能晚于结束日期');
    }
    if (from.isBefore(earliest) || to.isAfter(today)) {
      return const AppFailure(FailureCode.invalidEntry, '日期只能选 2020 年到今天');
    }
    return null;
  }
}
