import 'dart:convert';

import '../../../core/error/app_failure.dart';
import '../../../core/money/money.dart';
import '../../../core/result/result.dart';
import '../../ledger/entities/ledger_enums.dart';
import '../entities/parsed_bill.dart';

class ModelBillMapper {
  static Result<ParsedBill> parse(String raw, DateTime fallbackTime) {
    try {
      final decoded = jsonDecode(_extractJsonObject(raw));
      if (decoded is! Map) {
        return const Failure(AppFailure(FailureCode.parseFailed, '模型没有返回可用的账单结果'));
      }
      final json = decoded.map((key, value) => MapEntry(key.toString(), value));
      final amount = _readAmount(json['amountYuan'] ?? json['amount']);
      if (amount is Failure<Money>) {
        return Failure(amount.failure);
      }
      if (amount.requireValue.fen <= 0) {
        return const Failure(AppFailure(FailureCode.invalidAmount, '金额必须大于 0'));
      }
      final merchant = _readString(json['merchant']).trim();
      final channel = _normalizeChannel(_readString(json['channel']));
      final type = _readType(_readString(json['type']));
      if (type == null) {
        return const Failure(AppFailure(FailureCode.parseFailed, '模型没有判断出收支方向'));
      }
      final occurredAt = _readTime(_readString(json['occurredAt']), fallbackTime);
      final needsReview = _readFlag(json['needsReview']) || merchant.isEmpty;
      final reason = _readString(json['reason']).trim();
      return Success(
        ParsedBill(
          type: type,
          amount: amount.requireValue.abs(),
          merchant: merchant.isEmpty ? channel : merchant,
          occurredAt: occurredAt,
          channel: channel,
          confidence: needsReview ? 0.64 : 0.92,
          rawText: raw,
          needsReview: needsReview,
          reviewReason: needsReview
              ? (reason.isEmpty ? '模型结果需要确认' : reason)
              : null,
          categoryHint: _readString(json['categoryHint'] ?? json['category']).trim(),
        ),
      );
    } on FormatException {
      return const Failure(AppFailure(FailureCode.parseFailed, '模型返回的内容无法解析'));
    }
  }

  static String _extractJsonObject(String raw) {
    final trimmed = raw.trim();
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(trimmed);
    final body = (fence?.group(1) ?? trimmed).trim();
    final start = body.indexOf('{');
    final end = body.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const FormatException('missing json');
    }
    return body.substring(start, end + 1);
  }

  static Result<Money> _readAmount(Object? value) {
    if (value is num) {
      return Money.parseYuan(value.toString());
    }
    if (value is String) {
      return Money.parseYuan(value.replaceAll('¥', '').replaceAll('￥', '').trim());
    }
    return const Failure(AppFailure(FailureCode.invalidAmount, '模型没有识别到金额'));
  }

  static TransactionType? _readType(String raw) {
    final value = raw.trim().toLowerCase();
    if (value.contains('refund') || value.contains('退款')) {
      return TransactionType.refund;
    }
    if (value.contains('支付') || value.contains('付款') || value.contains('expense') || value.contains('支出')) {
      return TransactionType.expense;
    }
    if (value.contains('income') || value.contains('收入') || value.contains('收款')) {
      return TransactionType.income;
    }
    if (value.contains('transfer') || value.contains('转账')) {
      return TransactionType.transfer;
    }
    if (value.contains('expense') ||
        value.contains('支出') ||
        value.contains('支付') ||
        value.contains('付款')) {
      return TransactionType.expense;
    }
    return null;
  }

  static String _normalizeChannel(String raw) {
    if (raw.contains('微信') || raw.toLowerCase().contains('wechat') || raw.contains('财付通')) {
      return '微信';
    }
    if (raw.contains('支付宝') || raw.toLowerCase().contains('alipay')) {
      return '支付宝';
    }
    if (raw.contains('云闪付') || raw.contains('银联')) {
      return '云闪付';
    }
    return raw.trim().isEmpty ? '其他' : raw.trim();
  }

  static DateTime _readTime(String raw, DateTime fallback) {
    if (raw.trim().isEmpty) {
      return fallback;
    }
    final parsed = DateTime.tryParse(raw.trim().replaceFirst(' ', 'T'));
    if (parsed != null) {
      return parsed.isUtc ? parsed.toLocal() : parsed;
    }
    final match = RegExp(
      r'(20\d{2})[-/.年](\d{1,2})[-/.月](\d{1,2})日?[^\S\n]*(\d{1,2})?:?(\d{1,2})?:?(\d{1,2})?',
    ).firstMatch(raw);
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

  static String _readString(Object? value) => value == null ? '' : value.toString();

  static bool _readFlag(Object? value) {
    if (value == true || value == 1) return true;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true' || normalized == '1' || normalized == 'yes';
    }
    return false;
  }
}
