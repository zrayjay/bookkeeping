import '../../../core/error/app_failure.dart';
import '../../../domain/ledger/entities/category.dart';
import '../../../domain/ledger/entities/ledger_transaction.dart';
import '../../../domain/ledger/entities/transaction_query.dart';
import '../../../domain/ledger/services/transaction_query_matcher.dart';
import '../../../domain/ledger/services/transaction_query_validator.dart';

class LedgerQuerySession {
  LedgerQuerySession({
    required TransactionQuery initialQuery,
    TransactionQueryMatcher? matcher,
    TransactionQueryValidator? validator,
  })  : query = initialQuery,
        _matcher = matcher ?? const TransactionQueryMatcher(),
        _validator = validator ?? const TransactionQueryValidator();

  TransactionQuery query;
  final TransactionQueryMatcher _matcher;
  final TransactionQueryValidator _validator;

  AppFailure? validate(DateTime now) => _validator.validate(query, now);

  TransactionQueryResult apply({
    required List<LedgerTransaction> transactions,
    required List<Category> categories,
    required DateTime now,
  }) {
    return _matcher.apply(
      transactions: transactions,
      categories: categories,
      query: query,
      now: now,
    );
  }

  void replace(TransactionQuery next) {
    query = next;
  }
}
