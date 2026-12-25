enum FailureCode {
  invalidAmount,
  invalidEntry,
  invalidCategory,
  invalidAccount,
  parseFailed,
  ocrFailed,
  duplicateSuspected,
  notFound,
  storageFailed,
  captureFailed,
  modelFailed,
  importFailed,
  migrationFailed,
  updateFailed,
}

class AppFailure implements Exception {
  const AppFailure(this.code, this.message);

  final FailureCode code;
  final String message;

  @override
  String toString() => message;
}
