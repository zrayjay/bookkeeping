import 'money.dart';

const privacyMask = '****';

String privacyYuan(
  Money money, {
  required bool hidden,
  bool withSymbol = false,
}) {
  if (hidden) return privacyMask;
  return money.formatYuan(withSymbol: withSymbol);
}

String privacyFen(int fen, {required bool hidden, bool withSymbol = false}) {
  return privacyYuan(
    Money.fromFen(fen),
    hidden: hidden,
    withSymbol: withSymbol,
  );
}

String privacyText(String text, {required bool hidden}) {
  if (!hidden) return text;
  return text.replaceAll(RegExp(r'-?¥?\d+\.\d{2}'), privacyMask);
}
