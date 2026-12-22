import '../entities/ledger_transaction.dart';
import '../repositories/ledger_repository.dart';

class Deduper {
  const Deduper(this._repository);

  final LedgerRepository _repository;

  Future<bool> isExactDuplicate(String fingerprint) async {
    final existing = await _repository.findByFingerprint(fingerprint);
    return existing.isNotEmpty;
  }

  Future<LedgerTransaction?> findSuspectedDuplicate({
    required int amountFen,
    required DateTime occurredAt,
  }) async {
    final similar = await _repository.findRecentSimilar(
      amountFen: amountFen,
      around: occurredAt,
      window: const Duration(minutes: 2),
    );
    if (similar.isEmpty) {
      return null;
    }
    return similar.first;
  }
}
