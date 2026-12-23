import 'package:flutter/material.dart';

class CategoryVisual {
  const CategoryVisual({required this.icon, required this.tint});

  final IconData icon;
  final Color tint;
}

CategoryVisual categoryVisual(String? categoryId) {
  switch (categoryId) {
    case 'food':
      return const CategoryVisual(icon: Icons.restaurant_rounded, tint: Color(0xFFFF5C39));
    case 'transport':
      return const CategoryVisual(icon: Icons.directions_bus_rounded, tint: Color(0xFF2F6BFF));
    case 'daily':
      return const CategoryVisual(icon: Icons.shopping_basket_rounded, tint: Color(0xFFF5A524));
    case 'shopping':
      return const CategoryVisual(icon: Icons.shopping_bag_rounded, tint: Color(0xFF7A5AF8));
    case 'housing':
      return const CategoryVisual(icon: Icons.home_rounded, tint: Color(0xFF0E9F6E));
    case 'medical':
      return const CategoryVisual(icon: Icons.favorite_rounded, tint: Color(0xFFEE46BC));
    case 'fun':
      return const CategoryVisual(icon: Icons.sports_esports_rounded, tint: Color(0xFF6172F3));
    case 'salary':
      return const CategoryVisual(icon: Icons.payments_rounded, tint: Color(0xFF0E9F6E));
    case 'income_other':
      return const CategoryVisual(icon: Icons.south_west_rounded, tint: Color(0xFF0E9F6E));
    case 'other':
      return const CategoryVisual(icon: Icons.receipt_long_rounded, tint: Color(0xFF667085));
    default:
      return _customVisual(categoryId);
  }
}

CategoryVisual _customVisual(String? categoryId) {
  const icons = [
    Icons.label_rounded,
    Icons.star_rounded,
    Icons.pets_rounded,
    Icons.school_rounded,
    Icons.card_giftcard_rounded,
    Icons.flight_rounded,
    Icons.fitness_center_rounded,
    Icons.local_cafe_rounded,
  ];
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
  final seed = (categoryId ?? 'custom').hashCode.abs();
  return CategoryVisual(icon: icons[seed % icons.length], tint: tints[seed % tints.length]);
}
