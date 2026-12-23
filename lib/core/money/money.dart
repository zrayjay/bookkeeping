import '../error/app_failure.dart';
import '../result/result.dart';

/// Money is stored as integer fen to keep totals exact.
class Money implements Comparable<Money> {
  const Money.fromFen(this.fen);

  factory Money.zero() => const Money.fromFen(0);

  final int fen;

  bool get isZero => fen == 0;
  bool get isNegative => fen < 0;

  Money operator +(Money other) => Money.fromFen(fen + other.fen);
  Money operator -(Money other) => Money.fromFen(fen - other.fen);
  Money abs() => Money.fromFen(fen.abs());

  String formatYuan({bool withSymbol = true}) {
    final sign = fen < 0 ? '-' : '';
    final absFen = fen.abs();
    final yuan = absFen ~/ 100;
    final remainder = (absFen % 100).toString().padLeft(2, '0');
    final body = '$yuan.$remainder';
    return withSymbol ? '$sign¥$body' : '$sign$body';
  }

  static Result<Money> parseYuan(String raw) {
    final normalized = raw.trim().replaceAll(',', '').replaceAll('¥', '').replaceAll('￥', '');
    if (normalized.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额不能为空'));
    }
    final match = RegExp(r'^-?\d+(\.\d{1,2})?$').firstMatch(normalized);
    if (match == null) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额格式不正确'));
    }
    final negative = normalized.startsWith('-');
    final unsigned = negative ? normalized.substring(1) : normalized;
    final parts = unsigned.split('.');
    if (parts[0].length > 8) {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额超出范围'));
    }
    try {
      final yuan = int.parse(parts[0]);
      final fraction = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
      final fen = yuan * 100 + fraction;
      return Success(Money.fromFen(negative ? -fen : fen));
    } on FormatException {
      return const Failure(AppFailure(FailureCode.invalidAmount, '金额格式不正确'));
    }
  }

  @override
  int compareTo(Money other) => fen.compareTo(other.fen);

  @override
  bool operator ==(Object other) => other is Money && other.fen == fen;

  @override
  int get hashCode => fen.hashCode;

  @override
  String toString() => formatYuan();
}
