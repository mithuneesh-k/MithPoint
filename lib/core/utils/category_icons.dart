import 'package:flutter/material.dart';

class CategoryIcons {
  static IconData forName(String name) {
    return switch (name) {
      'restaurant' => Icons.restaurant_rounded,
      'shopping_basket' => Icons.shopping_basket_rounded,
      'local_dining' => Icons.local_dining_rounded,
      'directions_car' => Icons.directions_car_rounded,
      'school' => Icons.school_rounded,
      'movie' => Icons.movie_rounded,
      'shopping_bag' => Icons.shopping_bag_rounded,
      'favorite' => Icons.favorite_rounded,
      'spa' => Icons.spa_rounded,
      'receipt_long' => Icons.receipt_long_rounded,
      'autorenew' => Icons.autorenew_rounded,
      'home' => Icons.home_rounded,
      'flight' => Icons.flight_rounded,
      'card_giftcard' => Icons.card_giftcard_rounded,
      'work' => Icons.work_rounded,
      'laptop_mac' => Icons.laptop_mac_rounded,
      'storefront' => Icons.storefront_rounded,
      'redeem' => Icons.redeem_rounded,
      'attach_money' => Icons.attach_money_rounded,
      'water_drop' => Icons.water_drop_rounded,
      'fitness_center' => Icons.fitness_center_rounded,
      'self_improvement' => Icons.self_improvement_rounded,
      'menu_book' => Icons.menu_book_rounded,
      'code' => Icons.code_rounded,
      'coffee' => Icons.coffee_rounded,
      'pets' => Icons.pets_rounded,
      'sports_esports' => Icons.sports_esports_rounded,
      _ => Icons.category_rounded,
    };
  }

  static Color parseHex(String hex, Color fallback) {
    try {
      return Color(int.parse('0xFF${hex.replaceAll('#', '')}'));
    } catch (_) {
      return fallback;
    }
  }

  static const List<String> selectableIconNames = [
    'restaurant',
    'shopping_basket',
    'directions_car',
    'shopping_bag',
    'receipt_long',
    'movie',
    'favorite',
    'school',
    'home',
    'flight',
    'coffee',
    'work',
    'laptop_mac',
    'autorenew',
    'card_giftcard',
    'category',
  ];

  static const List<String> selectableColors = [
    '#1E90FF',
    '#0E6FE0',
    '#E65100',
    '#2E7D32',
    '#6A1B9A',
    '#C62828',
    '#00838F',
    '#AD1457',
    '#455A64',
  ];
}
