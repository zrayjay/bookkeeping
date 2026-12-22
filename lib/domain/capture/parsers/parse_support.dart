import '../../../core/money/money.dart';
import '../../../core/result/result.dart';
import '../../ledger/entities/ledger_enums.dart';
import '../entities/recognized_text.dart';

class ParseSupport {
  static const successWords = ['支付成功', '付款成功', '交易成功', '已支付', '支付完成'];
  static const incomeWords = ['收款成功', '已收款', '到账', '收款到账'];
  static const refundWords = ['退款成功', '已退款', '退款到账'];
  static const failWords = ['支付失败', '待支付', '已取消', '余额不足', '交易关闭'];
  static const skipAmountWords = ['原价', '优惠', '红包', '积分', '余额', '手续费', '立减', '折扣'];

  static bool containsAny(String text, List<String> words) {
    return words.any(text.contains);
  }

  static TransactionType? detectType(String text) {
    if (containsAny(text, failWords)) {
      return null;
    }
    if (containsAny(text, refundWords)) {
      return TransactionType.refund;
    }
    if (containsAny(text, incomeWords)) {
      return TransactionType.income;
    }
    if (containsAny(text, successWords) || text.contains('支付') || text.contains('付款')) {
      return TransactionType.expense;
    }
    return null;
  }

  static Result<Money> extractPaidAmount(RecognizedText text) {
    final candidates = <_AmountCandidate>[];
    for (var i = 0; i < text.lines.length; i++) {
      final line = text.lines[i];
      final skip = skipAmountWords.any(line.contains);
      final preferred = line.contains('实付') ||
          line.contains('支付金额') ||
          line.contains('付款金额') ||
          line.contains('实际支付');
      for (final match in RegExp(r'[¥￥]?\s*(\d+(?:\.\d{1,2})?)').allMatches(line)) {
        final parsed = Money.parseYuan(match.group(1)!);
        if (parsed is! Success<Money> || parsed.value.fen <= 0) {
          continue;
        }
        var score = 1;
        if (preferred) score += 5;
        if (line.contains('¥') || line.contains('￥')) score += 2;
        if (skip) score -= 4;
        candidates.add(_AmountCandidate(parsed.value, score, i));
      }
    }
    if (candidates.isEmpty) {
      return Money.parseYuan('');
    }
    candidates.sort((a, b) {
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      return a.lineIndex.compareTo(b.lineIndex);
    });
    return Success(candidates.first.amount);
  }

  static String extractMerchant(RecognizedText text, String fallback) {
    final labels = ['收款方', '商户全称', '商户名称', '交易对方', '对方账户', '商品'];
    for (var i = 0; i < text.lines.length; i++) {
      final line = text.lines[i].trim();
      for (final label in labels) {
        if (line.startsWith(label)) {
          final value = line.replaceFirst(label, '').replaceAll(':', '').replaceAll('：', '').trim();
          if (value.isNotEmpty) {
            return value;
          }
          if (i + 1 < text.lines.length) {
            return text.lines[i + 1].trim();
          }
        }
      }
    }

    for (var i = 0; i < text.lines.length; i++) {
      final line = text.lines[i];
      if ((line.contains('¥') || line.contains('￥') || RegExp(r'^\d+\.\d{2}$').hasMatch(line.trim())) &&
          i > 0) {
        final previous = text.lines[i - 1].trim();
        if (previous.isNotEmpty &&
            !containsAny(previous, successWords) &&
            !previous.contains('支付') &&
            previous.length <= 24) {
          return previous;
        }
      }
    }
    return fallback;
  }

  static DateTime extractTime(RecognizedText text, DateTime fallback) {
    final match = RegExp(
      r'(20\d{2})[-/.年](\d{1,2})[-/.月](\d{1,2})[日\s]*(\d{1,2})?:?(\d{1,2})?:?(\d{1,2})?',
    ).firstMatch(text.fullText);
    if (match == null) {
      return fallback;
    }
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      int.parse(match.group(4) ?? '${fallback.hour}'),
      int.parse(match.group(5) ?? '${fallback.minute}'),
      int.parse(match.group(6) ?? '0'),
    );
  }
}

class _AmountCandidate {
  const _AmountCandidate(this.amount, this.score, this.lineIndex);
  final Money amount;
  final int score;
  final int lineIndex;
}
