import '../../core/constants/app_constants.dart';

class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.type,
    required this.name,
    required this.isDefault,
    required this.sortOrder,
    required this.isActive,
  });

  final int id;
  final TransactionType type;
  final String name;
  final bool isDefault;
  final int sortOrder;
  final bool isActive;

  factory CategoryItem.fromMap(Map<String, Object?> map) {
    return CategoryItem(
      id: map['id']! as int,
      type: TransactionType.fromCode(map['type']! as String),
      name: map['name']! as String,
      isDefault: (map['is_default']! as int) == 1,
      sortOrder: map['sort_order']! as int,
      isActive: (map['is_active']! as int) == 1,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'type': type.code,
        'name': name,
        'is_default': isDefault ? 1 : 0,
        'sort_order': sortOrder,
        'is_active': isActive ? 1 : 0,
      };
}
