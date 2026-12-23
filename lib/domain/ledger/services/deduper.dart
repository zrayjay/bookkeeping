import '../repositories/ledger_repository.dart';

class Deduper {
  const Deduper(this._repository);

  final LedgerRepository _repository;

  Future<bool> isExactDuplicate(String fingerprint) async {
    final existing = await _repository.findByFingerprint(fingerprint);
    if (existing.isNotEmpty) return true;
    final drafts = await _repository.findDraftsByFingerprint(fingerprint);
    return drafts.isNotEmpty;
  }

  Future<bool> findSuspectedDuplicate({
    required int amountFen,
    required DateTime occurredAt,
  }) async {
    final similar = await _repository.findRecentSimilar(
      amountFen: amountFen,
      around: occurredAt,
      window: const Duration(minutes: 2),
    );
    if (similar.isNotEmpty) return true;
    final drafts = await _repository.listPendingDrafts();
    return drafts.any((draft) {
      final delta = draft.occurredAt.difference(occurredAt).abs();
      return draft.amount.fen == amountFen && delta <= const Duration(minutes: 2);
    });
  }
}
