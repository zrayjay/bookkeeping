import 'package:flutter/material.dart';

import '../../domain/ledger/category_icon_keys.dart';
import 'category_icon_catalog.dart';

class CategoryVisual {
  const CategoryVisual({required this.icon, required this.tint});

  final IconData icon;
  final Color tint;
}

CategoryVisual categoryVisual(String? categoryId, {String iconKey = ''}) {
  final resolvedKey = iconKey.trim().isNotEmpty
      ? iconKey.trim()
      : defaultIconKeyForCategory(categoryId);
  final option = isKnownCategoryIcon(resolvedKey)
      ? categoryIconOption(resolvedKey)
      : categoryIconOption(defaultIconKeyForCategory(categoryId));
  return CategoryVisual(icon: option.icon, tint: _tintFor(categoryId, resolvedKey));
}

Color _tintFor(String? categoryId, String iconKey) {
  switch (categoryId) {
    case 'food':
      return const Color(0xFFFF5C39);
    case 'transport':
      return const Color(0xFF2F6BFF);
    case 'daily':
      return const Color(0xFFF5A524);
    case 'shopping':
      return const Color(0xFF7A5AF8);
    case 'housing':
      return const Color(0xFF0E9F6E);
    case 'medical':
      return const Color(0xFFEE46BC);
    case 'fun':
      return const Color(0xFF6172F3);
    case 'salary':
    case 'income_other':
      return const Color(0xFF0E9F6E);
    case 'other':
      return const Color(0xFF667085);
  }
  const tints = [
    Color(0xFF2F6BFF),
    Color(0xFFFF5C39),
    Color(0xFF0E9F6E),
    Color(0xFF7A5AF8),
    Color(0xFFF5A524),
    Color(0xFFEE46BC),
    Color(0xFF6172F3),
    Color(0xFF0BA5EC),
  ];
  final seed = (iconKey.isEmpty ? categoryId ?? 'custom' : iconKey).hashCode.abs();
  return tints[seed % tints.length];
}
