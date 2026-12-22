enum FailureCode {
  invalidAmount,
  invalidEntry,
  parseFailed,
  ocrFailed,
  duplicateSuspected,
  notFound,
  storageFailed,
  captureFailed,
}

class AppFailure implements Exception {
  const AppFailure(this.code, this.message);

  final FailureCode code;
  final String message;

  @override
  String toString() => message;
}
