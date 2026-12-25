import '../../../core/money/money.dart';
import '../../../core/result/result.dart';
import '../../ledger/entities/ledger_enums.dart';
import '../entities/recognized_text.dart';

class ParseSupport {
  static const successWords = ['支付成功', '付款成功', '交易成功', '已支付', '支付完成', '付散成功', '付散咸功'];
  static const incomeWords = ['收款成功', '已收款', '到账', '收款到账'];
  static const refundWords = ['退款成功', '已退款', '退款到账'];
  static const failWords = ['支付失败', '待支付', '已取消', '余额不足', '交易关闭'];
  static const transferWords = ['转账成功', '已转账', '转账完成'];
  static const skipAmountWords = ['原价', '优惠', '红包', '积分', '余额', '手续费', '立减', '折扣', '订单金额', '订单全额', '订单全颜', '订单金颜'];
  static const _strongMerchantLabels = [
    '商户全称',
    '商户名称',
    '交易对方',
    '对方账户',
    '收款方全称',
    '收款方名称',
  ];
  static const _uiWords = [
    '主页',
    '当前状态',
    '当前狀态',
    '支付方式',
    '支付时间',
    '交易单号',
    '交易详情',
    '交易狀态',
    '交易状态',
    '交易服务',
    '留言',
    '账单',
    '全部账单',
    '账单详情',
    '账单管理',
    '账单分类',
    '支付成功',
    '付款成功',
    '二维码收款',
    '发起群收款',
    '对订单有疑惑',
    '查看详情',
    '查看明细',
    '查看交易详情',
    '去查看',
    '日报设置',
    '日振設置',
    '支付奖励',
    '服务推荐',
    '更多',
    '标签',
    '说明',
    '全称',
    '自动扣款',
    '订单金额',
    '订单全额',
    '订单全颜',
    '订单金颜',
    '碰一下立减',
    '立减',
    '付款方式',
    '收款方备注',
    '收单机构',
    '清算机构',
    '转账成功',
    '已转账',
    '转账完成',
    '云闪付',
    '收款成功',
    '退款成功',
    '收款到账',
    '退款到账',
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
    if (containsAny(text, transferWords)) {
      return TransactionType.transfer;
    }
    final paidSuccess = containsAny(text, successWords);
    if (containsAny(text, const ['收款成功', '收款到账']) ||
        (text.contains('到账') && !paidSuccess && !text.contains('退款'))) {
      return TransactionType.income;
    }
    if (text.contains('已收款') && !paidSuccess && !text.contains('支付') && !text.contains('付款')) {
      return TransactionType.income;
    }
    if (paidSuccess || text.contains('支付') || text.contains('付款')) {
      return TransactionType.expense;
    }
    return null;
  }

  static Result<Money> extractPaidAmount(RecognizedText text) {
    final candidates = <_AmountCandidate>[];
    Money? orderAmount;
    Money? discountAmount;
    for (var i = 0; i < text.lines.length; i++) {
      final line = _normalizeAmountLine(text.lines[i]);
      if (_shouldSkipAmountLine(line)) {
        continue;
      }
      final amounts = _amountsIn(line);
      if ((line.contains('订单金额') || RegExp(r'订单[金全][额颜顏]').hasMatch(line)) && amounts.isNotEmpty) {
        orderAmount = amounts.first;
      }
      if ((line.contains('立减') || line.contains('优惠') || line.contains('折扣')) && amounts.isNotEmpty) {
        discountAmount = amounts.first;
      }
      final preferred = line.contains('实付') ||
          line.contains('支付金额') ||
          line.contains('付款金额') ||
          line.contains('实际支付');
      if (skipAmountWords.any(line.contains) && !preferred) {
        continue;
      }
      final currency = _hasCurrencyMark(line);
      for (final match in RegExp(r'([+-])?\s*[¥￥yY]?\s*(\d{1,8}(?:\.\d{1,2})?)').allMatches(line)) {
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
        candidates.add(_AmountCandidate(parsed.value, score, i));
      }
    }
    final usable = candidates.where((item) => item.score > 0).toList();
    if (usable.isEmpty) {
      if (orderAmount != null && discountAmount != null && orderAmount.fen > discountAmount.fen) {
        return Success(Money.fromFen(orderAmount.fen - discountAmount.fen));
      }
      if (orderAmount != null) {
        return Success(orderAmount);
      }
      return Money.parseYuan('');
    }
    usable.sort((a, b) {
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      return a.lineIndex.compareTo(b.lineIndex);
    });
    return Success(usable.first.amount);
  }

  static String extractMerchant(RecognizedText text, String fallback) {
    final labeledStrong = _labeledMerchant(text, _strongMerchantLabels);
    final visual = _visualMerchant(text);
    if (visual != null) {
      return visual;
    }
    if (labeledStrong != null) {
      return labeledStrong;
    }
    for (final line in text.lines) {
      final payee = RegExp(r'给([\u4e00-\u9fffA-Za-z0-9_]+)').firstMatch(line);
      if (payee != null) {
        return payee.group(1)!;
      }
    }
    final labeledWeak = _labeledMerchant(text, const ['商品说明', '商品名称', '商品']);
    if (labeledWeak != null) {
      return labeledWeak;
    }
    return fallback;
  }

  static bool looksLikeMerchant(String raw) {
    final line = normalizeMerchant(raw);
    if (line.length < 2 || line.length > 24) {
      return false;
    }
    if (RegExp(r'[\u4e00-\u9fff]').allMatches(line).length < 2) {
      return false;
    }
    if (RegExp(r'^[A-Za-z]').hasMatch(line)) {
      return false;
    }
    if (RegExp(r'\d').hasMatch(line.replaceAll(RegExp(r'[A-Za-z]$'), ''))) {
      return false;
    }
    if (line.contains('(') || line.contains('（')) {
      return false;
    }
    if (_uiWords.any((word) => line == word || line.contains(word))) {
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
        line.contains('财付通') ||
        line.contains('详情') ||
        line.contains('明细') ||
        line.contains('设置') ||
        line.contains('設置') ||
        line.contains('立减') ||
        line.contains('碰一下') ||
        RegExp(r'订单[金全][额颜顏]').hasMatch(line)) {
      return false;
    }
    return RegExp(r'[\u4e00-\u9fff]').hasMatch(line);
  }

  static String normalizeMerchant(String raw) {
    return raw
        .trim()
        .replaceAll(RegExp(r'^[|<>〈〉《》\[\]【】•·,，.。:：;；!！?？\d\s]+'), '')
        .replaceAll(RegExp(r'[|<>〈〉《》\[\]【】•·,，.。:：;；!！?？\s]+$'), '')
        .replaceAll('狀', '状')
        .replaceAll('態', '态')
        .replaceAll('設置', '设置')
        .replaceAll('設', '设');
  }

  static DateTime extractTime(RecognizedText text, DateTime fallback) {
    final matches = RegExp(
      r'(20\d{2})[-/.年](\d{1,2})[-/.月](\d{1,2})日?[^\S\n]*(\d{1,2})?:?(\d{1,2})?:?(\d{1,2})?',
    ).allMatches(text.fullText).toList();
    if (matches.isEmpty) {
      final yesterday = RegExp(r'昨天\s*(\d{1,2}):(\d{2})').firstMatch(text.fullText);
      if (yesterday != null) {
        final day = fallback.subtract(const Duration(days: 1));
        return DateTime(
          day.year,
          day.month,
          day.day,
          int.parse(yesterday.group(1)!),
          int.parse(yesterday.group(2)!),
        );
      }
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
    final trimmed = _normalizeAmountLine(line);
    return _hasCurrencyMark(trimmed) || RegExp(r'^[+-]?\d+\.\d{2}$').hasMatch(trimmed);
  }

  static String? _labeledMerchant(RecognizedText text, List<String> labels) {
    for (var i = 0; i < text.lines.length; i++) {
      final line = text.lines[i].trim();
      if (line.startsWith('收款方备注')) {
        continue;
      }
      for (final label in labels) {
        if (!_lineHasLabel(line, label)) {
          continue;
        }
        final value = normalizeMerchant(
          line.replaceFirst(label, '').replaceAll(':', '').replaceAll('：', ''),
        );
        if (value.isNotEmpty && looksLikeMerchant(value)) {
          return value;
        }
        if (i + 1 < text.lines.length) {
          final next = normalizeMerchant(text.lines[i + 1]);
          if (looksLikeMerchant(next)) {
            return next;
          }
        }
      }
    }
    return null;
  }

  static bool _lineHasLabel(String line, String label) {
    if (line == label || line.startsWith('$label ') || line.startsWith('$label:') || line.startsWith('$label：')) {
      return true;
    }
    return line.startsWith(label) && label.length >= 4;
  }

  static String? _visualMerchant(RecognizedText text) {
    final amountIndex = text.lines.indexWhere(isAmountLine);
    String? best;
    var bestScore = -1 << 20;
    for (var i = 0; i < text.lines.length; i++) {
      final line = normalizeMerchant(text.lines[i]);
      if (!looksLikeMerchant(line)) {
        continue;
      }
      var score = 20 - i;
      if (amountIndex >= 0) {
        score += 8 - (i - amountIndex).abs();
        if (i < amountIndex) {
          score += 6;
        }
      }
      if (line.contains('店') || line.contains('公司')) {
        score += 12;
      }
      if (score > bestScore) {
        best = line;
        bestScore = score;
      }
    }
    return best;
  }

  static String _normalizeAmountLine(String line) {
    return line.replaceAll(',', '').replaceAll('，', '');
  }

  static bool _hasCurrencyMark(String line) {
    return line.contains('¥') ||
        line.contains('￥') ||
        RegExp(r'(^|[^A-Za-z])[yY]\s*\d').hasMatch(line);
  }

  static List<Money> _amountsIn(String line) {
    final amounts = <Money>[];
    for (final match in RegExp(r'(\d{1,8}(?:\.\d{1,2})?)').allMatches(line)) {
      final parsed = Money.parseYuan(match.group(1)!);
      if (parsed is Success<Money> && parsed.value.fen > 0) {
        amounts.add(parsed.value);
      }
    }
    return amounts;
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
}

class _AmountCandidate {
  const _AmountCandidate(this.amount, this.score, this.lineIndex);
  final Money amount;
  final int score;
  final int lineIndex;
}
