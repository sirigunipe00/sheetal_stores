enum InventoryFilter { all, inStock, lowStock, outOfStock }

extension InventoryFilterX on InventoryFilter {
  String get label => switch (this) {
        InventoryFilter.all => 'All',
        InventoryFilter.inStock => 'In stock',
        InventoryFilter.lowStock => 'Low stock',
        InventoryFilter.outOfStock => 'Out of stock',
      };

  String get rpcKey => switch (this) {
        InventoryFilter.all => 'all',
        InventoryFilter.inStock => 'in_stock',
        InventoryFilter.lowStock => 'low_stock',
        InventoryFilter.outOfStock => 'out_of_stock',
      };
}

class InventoryItem {
  const InventoryItem({
    required this.productId,
    required this.name,
    required this.category,
    required this.unit,
    required this.price,
    required this.imageUrl,
    required this.stockQty,
    required this.isAvailable,
    this.updatedAt,
  });

  final int productId;
  final String name;
  final String category;
  final String unit;
  final int price;
  final String imageUrl;
  final int stockQty;
  final bool isAvailable;
  final DateTime? updatedAt;

  /// Matches the customer catalog rule: available AND stockQty > 0.
  bool get inStock => isAvailable && stockQty > 0;

  /// Low stock threshold matching store_list_inventory (1..20).
  bool get isLowStock => inStock && stockQty <= 20;

  InventoryItem copyWith({
    int? stockQty,
    bool? isAvailable,
    DateTime? updatedAt,
  }) {
    return InventoryItem(
      productId: productId,
      name: name,
      category: category,
      unit: unit,
      price: price,
      imageUrl: imageUrl,
      stockQty: stockQty ?? this.stockQty,
      isAvailable: isAvailable ?? this.isAvailable,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory InventoryItem.fromMap(Map<String, dynamic> map) {
    return InventoryItem(
      productId: _asInt(map['product_id']),
      name: map['name']?.toString().trim().isNotEmpty == true
          ? map['name'].toString().trim()
          : 'Product',
      category: map['category']?.toString().trim() ?? '',
      unit: map['unit']?.toString().trim() ?? '',
      price: _asInt(map['price']),
      imageUrl: map['image_url']?.toString().trim() ?? '',
      stockQty: _asInt(map['stock_qty']),
      isAvailable: map['is_available'] == true,
      updatedAt: _parseTime(map['updated_at']),
    );
  }
}

class InventorySummary {
  const InventorySummary({
    this.total = 0,
    this.inStock = 0,
    this.lowStock = 0,
    this.outOfStock = 0,
    this.units = 0,
  });

  final int total;
  final int inStock;
  final int lowStock;
  final int outOfStock;
  final int units;

  factory InventorySummary.fromMap(Map<String, dynamic> map) {
    return InventorySummary(
      total: _asInt(map['total']),
      inStock: _asInt(map['in_stock']),
      lowStock: _asInt(map['low_stock']),
      outOfStock: _asInt(map['out_of_stock']),
      units: _asInt(map['units']),
    );
  }
}

class InventoryPage {
  const InventoryPage({
    required this.items,
    required this.hasMore,
    required this.summary,
  });

  final List<InventoryItem> items;
  final bool hasMore;
  final InventorySummary summary;
}

int _asInt(dynamic value) {
  if (value is num) return value.round();
  return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
}

DateTime? _parseTime(dynamic raw) {
  if (raw == null) return null;
  return DateTime.tryParse(raw.toString())?.toLocal();
}
