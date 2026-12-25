import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/chat/entities/chat_faq.dart';
import '../../domain/chat/ports/chat_faq_store.dart';

class DeviceChatFaqStore implements ChatFaqStore {
  static const _key = 'chat_faqs_v1';

  @override
  Future<List<ChatFaq>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) {
      await save(ChatFaq.defaults);
      return List.of(ChatFaq.defaults);
    }
    try {
      return _decode(jsonDecode(raw));
    } catch (_) {
      return List.of(ChatFaq.defaults);
    }
  }

  @override
  Future<void> save(List<ChatFaq> faqs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_encode(faqs)));
  }

  static List<Map<String, dynamic>> _encode(List<ChatFaq> faqs) {
    return [
      for (final faq in faqs)
        {
          'id': faq.id,
          'text': faq.text,
          'sortOrder': faq.sortOrder,
        },
    ];
  }

  static List<ChatFaq> _decode(Object? raw) {
    if (raw is! List) return List.of(ChatFaq.defaults);
    final faqs = <ChatFaq>[
      for (final item in raw)
        if (item is Map)
          ChatFaq(
            id: item['id']?.toString() ?? '',
            text: item['text']?.toString() ?? '',
            sortOrder: item['sortOrder'] is int
                ? item['sortOrder'] as int
                : int.tryParse(item['sortOrder']?.toString() ?? '') ?? 0,
          ),
    ].where((item) => item.id.isNotEmpty && item.text.trim().isNotEmpty).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return faqs;
  }
}
