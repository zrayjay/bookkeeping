import 'dart:convert';

import '../../../domain/ledger/entities/ledger_enums.dart';
import '../../../domain/chat/entities/chat_action.dart';

class ChatToolArgs {
  const ChatToolArgs(this.raw);

  final Map<String, dynamic> raw;

  factory ChatToolArgs.parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      return const ChatToolArgs({});
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return ChatToolArgs(decoded.map((key, value) => MapEntry(key.toString(), value)));
      }
    } catch (_) {}
    return const ChatToolArgs({});
  }

  String string(String key) {
    final value = raw[key];
    if (value == null) return '';
    if (value is num) {
      return value % 1 == 0 ? value.toInt().toString() : value.toString();
    }
    return value.toString().trim();
  }

  int? integer(String key) {
    final value = raw[key];
    if (value is int) return value;
    if (value is num) return value.round();
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return null;
    final direct = int.tryParse(text);
    if (direct != null) return direct;
    final digits = RegExp(r'-?\d+').firstMatch(text);
    return digits == null ? null : int.tryParse(digits.group(0)!);
  }

  ChatQueryPeriod period() {
    switch (analysisPeriod()) {
      case 'today':
        return ChatQueryPeriod.today;
      case 'year':
        return ChatQueryPeriod.year;
      default:
        return ChatQueryPeriod.month;
    }
  }

  String analysisPeriod() {
    switch (string('period').toLowerCase()) {
      case 'today':
      case 'day':
      case '今日':
      case '今天':
        return 'today';
      case 'week':
      case '周':
      case '本周':
      case '近7天':
      case '最近7天':
      case '近七天':
        return 'week';
      case 'year':
      case '年':
      case '今年':
      case '本年':
        return 'year';
      case 'month':
      case '月':
      case '本月':
      case '':
        return 'month';
      default:
        return 'month';
    }
  }

  DateTime? month() {
    final text = string('month');
    final match = RegExp(r'^(\d{4})\s*[-/.年]\s*(\d{1,2})').firstMatch(text);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    if (month < 1 || month > 12) return null;
    return DateTime(year, month);
  }

  int? year() {
    final parsed = integer('year');
    if (parsed != null) return parsed;
    return month()?.year;
  }

  List<String> names() => namesFor('names');

  List<String> namesFor(String key) {
    final value = raw[key];
    if (value is List) {
      return [
        for (final item in value)
          if (item.toString().trim().isNotEmpty) item.toString().trim(),
      ];
    }
    final text = string(key);
    if (text.isEmpty) return const [];
    return [
      for (final item in text.split(RegExp(r'[,，、\n]')))
        if (item.trim().isNotEmpty) item.trim(),
    ];
  }

  bool? flag(String key) {
    switch (string(key).toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
      case '是':
      case '开启':
      case '打开':
        return true;
      case 'false':
      case '0':
      case 'no':
      case '否':
      case '关闭':
        return false;
      default:
        return null;
    }
  }

  DateTime? time(String key) {
    final text = string(key);
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  TransactionType? type({bool allowAll = false}) {
    switch (string('type').toLowerCase()) {
      case 'expense':
      case '支出':
        return TransactionType.expense;
      case 'income':
      case '收入':
        return TransactionType.income;
      case 'transfer':
      case '转账':
        return TransactionType.transfer;
      case 'refund':
      case '退款':
        return TransactionType.refund;
      case 'all':
      case '全部':
        return allowAll ? null : null;
      default:
        return null;
    }
  }
}

Map<String, dynamic> objectSchema({
  required Map<String, dynamic> properties,
  List<String> required = const [],
}) {
  return {
    'type': 'object',
    'properties': properties,
    if (required.isNotEmpty) 'required': required,
  };
}

Map<String, dynamic> stringProp(String description) => {
      'type': 'string',
      'description': description,
    };
