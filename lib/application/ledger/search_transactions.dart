import '../../core/result/result.dart';
import '../../domain/ledger/entities/transaction_query.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import '../../domain/ledger/services/transaction_query_matcher.dart';
import '../../domain/ledger/services/transaction_query_validator.dart';

class SearchTransactions {
  SearchTransactions(
    this._repository, {
    TransactionQueryMatcher? matcher,
    TransactionQueryValidator? validator,
  })  : _matcher = matcher ?? const TransactionQueryMatcher(),
        _validator = validator ?? const TransactionQueryValidator();

  final LedgerRepository _repository;
  final TransactionQueryMatcher _matcher;
  final TransactionQueryValidator _validator;

  Future<Result<TransactionQueryResult>> call({
    required TransactionQuery query,
    required DateTime now,
  }) async {
    final invalid = _validator.validate(query, now);
    if (invalid != null) return Failure(invalid);
    await _repository.ensureSeeded();
    final result = _matcher.apply(
      transactions: await _repository.listTransactions(),
      categories: await _repository.listCategories(),
      query: query,
      now: now,
    );
    return Success(result);
  }
}
