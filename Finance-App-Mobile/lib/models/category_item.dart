import 'package:flutter/material.dart';

enum CategoryType { income, expense }

/// Ikon bawaan. Label dipakai untuk teks di kanan "Category icon".
class CategoryIcon {
  const CategoryIcon(this.icon, this.label);

  final IconData icon;
  final String label;
}

const Map<String, CategoryIcon> categoryIcons = {
  'food': CategoryIcon(Icons.restaurant_outlined, 'Food icon'),
  'bank': CategoryIcon(Icons.account_balance_outlined, 'Bank icon'),
  'car': CategoryIcon(Icons.directions_car_outlined, 'Car icon'),
  'briefcase': CategoryIcon(Icons.work_outline_rounded, 'Briefcase icon'),
  'film': CategoryIcon(Icons.movie_outlined, 'Film icon'),
  'bag': CategoryIcon(Icons.shopping_bag_outlined, 'Shopping icon'),
  'wallet': CategoryIcon(Icons.account_balance_wallet_outlined, 'Wallet icon'),
  'phone': CategoryIcon(Icons.smartphone_outlined, 'Phone icon'),
  'cash': CategoryIcon(Icons.payments_outlined, 'Cash icon'),
  'dollar': CategoryIcon(Icons.attach_money_rounded, 'Dollar icon'),
  'target': CategoryIcon(Icons.track_changes_rounded, 'Target icon'),
  'transfer': CategoryIcon(Icons.swap_horiz_rounded, 'Transfer icon'),
  'person': CategoryIcon(Icons.person_outline_rounded, 'Person icon'),
  'shield': CategoryIcon(Icons.shield_outlined, 'Shield icon'),
  'settings': CategoryIcon(Icons.settings_outlined, 'Settings icon'),
  'bell': CategoryIcon(Icons.notifications_none_rounded, 'Bell icon'),
};

const Map<String, String> _webIconAliases = {
  'utensils': 'food',
  'landmark': 'bank',
  'shopping-bag': 'bag',
  'smartphone': 'phone',
  'credit-card': 'wallet',
  'dollar-sign': 'dollar',
};

/// Memisahkan field `icon` / `emoji` dari response backend menjadi `(iconKey, emoji)`.
/// Backend hanya memakai satu field `icon` untuk nama ikon maupun karakter emoji.
({String? iconKey, String? emoji}) resolveCategoryIcon(
  dynamic rawIcon,
  dynamic rawEmoji,
) {
  final emojiStr = rawEmoji?.toString().trim();
  if (emojiStr != null && emojiStr.isNotEmpty && emojiStr != 'null') {
    return (iconKey: null, emoji: emojiStr);
  }

  final iconStr = rawIcon?.toString().trim();
  if (iconStr == null || iconStr.isEmpty || iconStr == 'null') {
    return (iconKey: null, emoji: null);
  }

  if (categoryIcons.containsKey(iconStr)) {
    return (iconKey: iconStr, emoji: null);
  }

  final alias = _webIconAliases[iconStr.toLowerCase()];
  if (alias != null) {
    return (iconKey: alias, emoji: null);
  }

  if (iconStr.runes.any((r) => r > 127)) {
    return (iconKey: null, emoji: iconStr);
  }

  return (iconKey: iconStr, emoji: null);
}

class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    required this.type,
    this.iconKey,
    this.emoji,
  });

  final String id;
  final String name;
  final CategoryType type;

  /// Salah satu dari [categoryIcons]. Kosong jika memakai emoji.
  final String? iconKey;

  /// Emoji buatan user. Jika diisi, emoji dipakai menggantikan ikon.
  final String? emoji;

  bool get isIncome => type == CategoryType.income;

  CategoryItem copyWith({
    String? name,
    CategoryType? type,
    String? iconKey,
    String? emoji,
  }) {
    return CategoryItem(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      iconKey: iconKey ?? this.iconKey,
      emoji: emoji ?? this.emoji,
    );
  }
}

/// Daftar kategori bawaan jika belum ada dari backend
const List<CategoryItem> sampleCategories = [];