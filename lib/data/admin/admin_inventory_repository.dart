import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sheetal_stores/data/models/warehouse.dart';
import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/services/supabase_service.dart';

class AdminStockLog {
  const AdminStockLog({
    required this.id,
    required this.productId,
    required this.productName,
    required this.qtyAdded,
    required this.previousQty,
    required this.newQty,
    required this.source,
    required this.scannedByName,
    required this.createdAt,
  });

  final String id;
  final int productId;
  final String productName;
  final int qtyAdded;
  final int previousQty;
  final int newQty;
  final String source;
  final String scannedByName;
  final DateTime createdAt;

  factory AdminStockLog.fromMap(Map<String, dynamic> map) {
    return AdminStockLog(
      id: map['id']?.toString() ?? '',
      productId: _asInt(map['product_id']),
      productName: map['product_name']?.toString() ?? 'Product',
      qtyAdded: _asInt(map['qty_added']),
      previousQty: _asInt(map['previous_qty']),
      newQty: _asInt(map['new_qty']),
      source: map['source']?.toString() ?? '',
      scannedByName: map['scanned_by_name']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class AdminInventoryPage {
  const AdminInventoryPage({
    required this.items,
    required this.summary,
    required this.hasMore,
    this.lowStockThreshold = 20,
  });

  final List<InventoryItem> items;
  final InventorySummary summary;
  final bool hasMore;
  final int lowStockThreshold;
}

enum AdminStockMode { add, reduce, set }

extension AdminStockModeX on AdminStockMode {
  String get rpc => switch (this) {
        AdminStockMode.add => 'add',
        AdminStockMode.reduce => 'reduce',
        AdminStockMode.set => 'set',
      };
}

class AdminInventoryRepository {
  AdminInventoryRepository();

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<Warehouse>> fetchStores() async {
    if (!SupabaseGate.ready) return const [];
    final data = await _client
        .from('warehouses')
        .select()
        .eq('is_active', true)
        .order('is_central', ascending: false)
        .order('name', ascending: true);
    return (data as List)
        .whereType<Map>()
        .map((e) => Warehouse.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<AdminInventoryPage> fetchInventory({
    required String warehouseId,
    String search = '',
    InventoryFilter filter = InventoryFilter.all,
    String sort = 'name_asc',
    int offset = 0,
    int limit = 40,
  }) async {
    if (!SupabaseGate.ready) {
      return const AdminInventoryPage(
        items: [],
        summary: InventorySummary(),
        hasMore: false,
      );
    }

    final res = await _client.rpc(
      'admin_list_warehouse_inventory',
      params: {
        'p_warehouse_id': warehouseId,
        'p_search': search.trim().isEmpty ? null : search.trim(),
        'p_filter': filter.rpcKey,
        'p_sort': sort,
        'p_offset': offset,
        'p_limit': limit,
      },
    );

    final map = Map<String, dynamic>.from(res as Map);
    final summaryMap = map['summary'] is Map
        ? Map<String, dynamic>.from(map['summary'] as Map)
        : <String, dynamic>{};
    final items = (map['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => InventoryItem.fromMap(Map<String, dynamic>.from(e)))
        .toList();

    return AdminInventoryPage(
      items: items,
      summary: InventorySummary.fromMap(summaryMap),
      hasMore: map['has_more'] == true,
      lowStockThreshold: _asInt(summaryMap['low_stock_threshold'], fallback: 20),
    );
  }

  Future<Map<String, dynamic>> adjustStock({
    required String warehouseId,
    required int productId,
    required AdminStockMode mode,
    required int qty,
    String? reason,
  }) async {
    final res = await _client.rpc(
      'admin_adjust_warehouse_stock',
      params: {
        'p_warehouse_id': warehouseId,
        'p_product_id': productId,
        'p_mode': mode.rpc,
        'p_qty': qty,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<AdminStockLog>> fetchStockLogs({
    required String warehouseId,
    int limit = 40,
  }) async {
    final res = await _client.rpc(
      'admin_list_stock_logs',
      params: {
        'p_warehouse_id': warehouseId,
        'p_limit': limit,
      },
    );
    return (res as List? ?? const [])
        .whereType<Map>()
        .map((e) => AdminStockLog.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }
}

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is num) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
