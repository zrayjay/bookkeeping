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
  static const _merchantLabels = ['商户全称', '商户名称', '交易对方', '对方账户', '商品', '收款方'];
  static const _uiWords = [
    '主页',
    '当前状态',
    '支付方式',
    '支付时间',
    '交易单号',
    '交易详情',
    '交易服务',
    '留言',
    '账单',
    '全部账单',
    '支付成功',
    '付款成功',
    '二维码收款',
    '发起群收款',
    '对订单有疑惑',
  ];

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
      if (_shouldSkipAmountLine(line)) {
        continue;
      }
      final skip = skipAmountWords.any(line.contains);
      final preferred = line.contains('实付') ||
          line.contains('支付金额') ||
          line.contains('付款金额') ||
          line.contains('实际支付');
      final currency = line.contains('¥') || line.contains('￥');
      for (final match in RegExp(r'([+-])?\s*[¥￥]?\s*(\d{1,8}(?:\.\d{1,2})?)').allMatches(line)) {
        final raw = match.group(2)!;
        final hasDecimal = raw.contains('.');
        if (!hasDecimal && !currency && !preferred) {
          continue;
        }
        final parsed = Money.parseYuan(raw);
        if (parsed is! Success<Money> || parsed.value.fen <= 0) {
          continue;
        }
        var score = 1;
        if (preferred) score += 5;
        if (currency) score += 2;
        if (raw.endsWith('.00') || RegExp(r'\.\d{2}$').hasMatch(raw)) score += 6;
        if (match.group(1) != null) score += 3;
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
    for (var i = 0; i < text.lines.length; i++) {
      final line = text.lines[i].trim();
      if (line.startsWith('收款方备注')) {
        continue;
      }
      for (final label in _merchantLabels) {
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

    final amountIndex = text.lines.indexWhere(isAmountLine);
    String? nearestMerchant;
    var nearestDistance = 1 << 20;
    for (var i = 0; i < text.lines.length; i++) {
      final line = text.lines[i].trim();
      if (!_looksLikeMerchant(line)) {
        continue;
      }
      final distance = amountIndex < 0 ? i : (i - amountIndex).abs();
      if (distance < nearestDistance) {
        nearestMerchant = line;
        nearestDistance = distance;
      }
    }
    if (nearestMerchant != null) {
      return nearestMerchant;
    }

    for (final line in text.lines) {
      final payee = RegExp(r'给([\u4e00-\u9fffA-Za-z0-9_]+)').firstMatch(line);
      if (payee != null) {
        return payee.group(1)!;
      }
    }
    return fallback;
  }

  static DateTime extractTime(RecognizedText text, DateTime fallback) {
    final matches = RegExp(
      r'(20\d{2})[-/.年](\d{1,2})[-/.月](\d{1,2})日?[^\S\n]*(\d{1,2})?:?(\d{1,2})?:?(\d{1,2})?',
    ).allMatches(text.fullText).toList();
    if (matches.isEmpty) {
      return fallback;
    }
    final timed = matches.where((item) => item.group(4) != null);
    final match = timed.isNotEmpty ? timed.last : matches.last;
    final hour = int.parse(match.group(4) ?? '${fallback.hour}');
    final minute = int.parse(match.group(5) ?? '${fallback.minute}');
    final second = int.parse(match.group(6) ?? '0');
    if (hour > 23 || minute > 59 || second > 59) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        fallback.hour,
        fallback.minute,
      );
    }
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      hour,
      minute,
      second,
    );
  }

  static bool isAmountLine(String line) {
    final trimmed = line.trim();
    return trimmed.contains('¥') ||
        trimmed.contains('￥') ||
        RegExp(r'^[+-]?\d+\.\d{2}$').hasMatch(trimmed);
  }

  static bool _shouldSkipAmountLine(String line) {
    if (line.contains('交易单号') || line.contains('订单号') || line.contains('商户单号')) {
      return true;
    }
    if (RegExp(r'\d{9,}').hasMatch(line)) {
      return true;
    }
    if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(line.trim())) {
      return true;
    }
    if (RegExp(r'20\d{2}[-/.年]').hasMatch(line)) {
      return true;
    }
    return false;
  }

  static bool _looksLikeMerchant(String line) {
    if (line.length < 2 || line.length > 20) {
      return false;
    }
    if (RegExp(r'\d').hasMatch(line) || line.contains('(') || line.contains('（')) {
      return false;
    }
    if (_uiWords.any(line.contains)) {
      return false;
    }
    if (containsAny(line, successWords) ||
        line.contains('支付') ||
        line.contains('付款') ||
        line.contains('银行') ||
        line.contains('銀行') ||
        line.contains('卡') ||
        line.contains('备注') ||
        line.contains('服务') ||
        line.contains('交易') ||
        line.contains('财付通')) {
      return false;
    }
    return RegExp(r'[\u4e00-\u9fff]').hasMatch(line);
  }
}

class _AmountCandidate {
  const _AmountCandidate(this.amount, this.score, this.lineIndex);
  final Money amount;
  final int score;
  final int lineIndex;
}
