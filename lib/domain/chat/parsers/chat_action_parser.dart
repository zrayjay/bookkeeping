import 'dart:convert';

import '../../ledger/entities/ledger_enums.dart';
import '../entities/chat_action.dart';

class ChatActionParser {
  static ChatAction parse(String raw) {
    final json = _decode(raw);
    if (json == null) {
      return ChatAction(intent: ChatIntent.chat, reply: raw.trim());
    }
    final intent = _intent(_readString(json['intent']));
    final reply = _readString(json['reply']).trim();
    return ChatAction(
      intent: intent,
      reply: reply.isEmpty ? raw.trim() : reply,
      query: intent == ChatIntent.query ? _query(json['query']) : null,
      record: intent == ChatIntent.record ? _record(json['record']) : null,
    );
  }

  static Map<String, dynamic>? _decode(String raw) {
    final extracted = _extractJsonObject(raw);
    if (extracted == null) return null;
    try {
      final decoded = jsonDecode(extracted);
      if (decoded is! Map) return null;
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    } catch (_) {
      return null;
    }
  }

  static String? _extractJsonObject(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    return raw.substring(start, end + 1);
  }

  static ChatIntent _intent(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'query':
      case 'ask':
      case 'summary':
        return ChatIntent.query;
      case 'record':
      case 'add':
      case 'book':
        return ChatIntent.record;
      default:
        return ChatIntent.chat;
    }
  }

  static ChatQuerySpec _query(Object? raw) {
    final json = raw is Map ? raw.map((key, value) => MapEntry(key.toString(), value)) : const <String, dynamic>{};
    return ChatQuerySpec(
      period: _period(_readString(json['period'])),
      month: _month(_readString(json['month'])),
      type: _type(_readString(json['type'])),
      category: _readString(json['category']).trim(),
      merchant: _readString(json['merchant']).trim(),
      account: _readString(json['account']).trim(),
      amountYuan: _readString(json['amountYuan'] ?? json['amount']).trim(),
      minYuan: _readString(json['minYuan']).trim(),
      maxYuan: _readString(json['maxYuan']).trim(),
      overYuan: _readString(json['overYuan']).trim(),
      underYuan: _readString(json['underYuan']).trim(),
    );
  }

  static ChatRecordSpec? _record(Object? raw) {
    if (raw is! Map) return null;
    final json = raw.map((key, value) => MapEntry(key.toString(), value));
    final amount = _readString(json['amountYuan'] ?? json['amount']).trim();
    final type = _type(_readString(json['type'])) ?? TransactionType.expense;
    if (amount.isEmpty) return null;
    return ChatRecordSpec(
      type: type,
      amountYuan: amount,
      merchant: _readString(json['merchant']).trim(),
      category: _readString(json['category']).trim(),
      account: _readString(json['account']).trim(),
      counterAccount: _readString(json['counterAccount']).trim(),
      occurredAt: _time(_readString(json['occurredAt'])),
      note: _readString(json['note']).trim(),
    );
  }

  static ChatQueryPeriod _period(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'today':
      case 'day':
        return ChatQueryPeriod.today;
      case 'year':
        return ChatQueryPeriod.year;
      default:
        return ChatQueryPeriod.month;
    }
  }

  static TransactionType? _type(String raw) {
    switch (raw.trim().toLowerCase()) {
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
        return null;
      default:
        return null;
    }
  }

  static DateTime? _month(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(raw.trim());
    if (match == null) return null;
    return DateTime(int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  static DateTime? _time(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  static String _readString(Object? value) => value?.toString() ?? '';
}
