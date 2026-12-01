import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/models/store_account.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StoreRespondResult {
  const StoreRespondResult({required this.action, this.newWarehouseName});

  final String action;
  final String? newWarehouseName;

  bool get accepted => action == 'accepted';
  bool get reassigned => action == 'reassigned';
  bool get rejected => action == 'rejected';
}

class StoreRepository {
  StoreRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  Future<StoreAccount?> fetchAccount(String userId) async {
    final row = await _db
        .from('store_accounts')
        .select(
          'id, full_name, phone, email, is_active, warehouse_id, '
          'warehouses(id, code, name, address, city, phone, gstin, auto_accept, is_active)',
        )
        .eq('id', userId)
        .maybeSingle();
    if (row == null) return null;
    final account = StoreAccount.fromMap(row);
    if (!account.isActive || account.warehouseId.isEmpty) return null;
    return account;
  }

  /// Orders still in progress (incoming + active). There are only ever a few.
  Future<List<StoreOrder>> fetchOpenOrders(String warehouseId) async {
    final data = await _db
        .from('orders')
        .select()
        .eq('warehouse_id', warehouseId)
        .inFilter('status', const ['placed', 'preparing', 'out_for_delivery'])
        .order('created_at', ascending: false);
    return _asOrders(data);
  }

  /// Today's delivered orders for the Delivered pill on the Orders screen.
  Future<List<StoreOrder>> fetchDeliveredToday(String warehouseId) async {
    final bounds = HistoryRange.today.bounds();
    final data = await _db
        .from('orders')
        .select()
        .eq('warehouse_id', warehouseId)
        .eq('store_status', 'accepted')
        .eq('status', 'delivered')
        .gte('created_at', _wallTime(bounds.from!))
        .lt('created_at', _wallTime(bounds.to!))
        .order('created_at', ascending: false)
        .limit(50);
    return _asOrders(data);
  }

  /// One page of store orders filtered by status chip and date range (20/page).
  Future<HistoryPage> fetchStoreOrdersPage({
    required String warehouseId,
    required OrderStatusFilter statusFilter,
    required HistoryRange range,
    int offset = 0,
    int limit = 20,
  }) async {
    final bounds = range.bounds();
    var query = _db
        .from('orders')
        .select()
        .eq('warehouse_id', warehouseId)
        .neq('status', 'awaiting_payment');

    switch (statusFilter) {
      case OrderStatusFilter.all:
        query = query.or(
          'status.in.(placed,preparing,out_for_delivery),'
          'store_status.eq.rejected,'
          'and(store_status.eq.accepted,status.in.(delivered,cancelled))',
        );
      case OrderStatusFilter.pending:
        query = query.eq('store_status', 'pending').eq('status', 'placed');
      case OrderStatusFilter.preparing:
        query = query
            .eq('store_status', 'accepted')
            .inFilter('status', const ['placed', 'preparing'])
            .isFilter('store_packed_at', null);
      case OrderStatusFilter.ready:
        query = query
            .eq('store_status', 'accepted')
            .inFilter('status', const ['placed', 'preparing'])
            .not('store_packed_at', 'is', null);
      case OrderStatusFilter.outForDelivery:
        query = query.eq('status', 'out_for_delivery');
      case OrderStatusFilter.delivered:
        query = query.eq('store_status', 'accepted').eq('status', 'delivered');
    }

    if (bounds.from != null) query = query.gte('created_at', _wallTime(bounds.from!));
    if (bounds.to != null) query = query.lt('created_at', _wallTime(bounds.to!));

    final data = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit);
    final rows = _asOrders(data);
    return HistoryPage(
      rows: rows.take(limit).toList(),
      hasMore: rows.length > limit,
    );
  }

  /// One page of finished orders this store accepted or rejected.
  Future<HistoryPage> fetchHistoryPage({
    required String warehouseId,
    required HistoryRange range,
    int offset = 0,
    int limit = 20,
  }) async {
    final bounds = range.bounds();
    var query = _db
        .from('orders')
        .select()
        .eq('warehouse_id', warehouseId)
        .or(
          'store_status.eq.rejected,'
          'and(store_status.eq.accepted,status.in.(delivered,cancelled))',
        );
    if (bounds.from != null) query = query.gte('created_at', _wallTime(bounds.from!));
    if (bounds.to != null) query = query.lt('created_at', _wallTime(bounds.to!));
    // One extra row tells us whether another page exists.
    final data = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit);
    final rows = _asOrders(data);
    return HistoryPage(
      rows: rows.take(limit).toList(),
      hasMore: rows.length > limit,
    );
  }

  Future<HistorySummary> fetchHistorySummary(HistoryRange range) async {
    final bounds = range.bounds();
    final raw = await _db.rpc('store_history_summary', params: {
      if (bounds.from != null) 'p_from': _wallTime(bounds.from!),
      if (bounds.to != null) 'p_to': _wallTime(bounds.to!),
    });
    if (raw is! Map) return const HistorySummary();
    return HistorySummary.fromMap(Map<String, dynamic>.from(raw));
  }

  /// orders.created_at is stored as IST wall time without an offset.
  static String _wallTime(DateTime local) =>
      DateTime(local.year, local.month, local.day, local.hour, local.minute)
          .toIso8601String();

  List<StoreOrder> _asOrders(dynamic data) => [
        for (final row in data as List) StoreOrder.fromMap(Map<String, dynamic>.from(row as Map)),
      ];

  Future<StoreRespondResult> respond({
    required String orderId,
    required String action,
    String? reason,
  }) async {
    final raw = await _db.rpc(
      'store_respond_order',
      params: {
        'p_order_id': orderId,
        'p_action': action,
        if (reason != null && reason.trim().isNotEmpty) 'p_reason': reason.trim(),
      },
    );
    if (raw is! Map) {
      return StoreRespondResult(action: action);
    }
    return StoreRespondResult(
      action: raw['action']?.toString() ?? action,
      newWarehouseName: raw['new_warehouse_name']?.toString(),
    );
  }

  Future<void> markPacked(String orderId) async {
    await _db.rpc('store_mark_packed', params: {'p_order_id': orderId});
  }

  /// Orders past 60 seconds: auto-accepted (if enabled) or moved to the next store.
  Future<void> processDue() async {
    await _db.rpc('store_process_due');
  }

  Future<bool> setAutoAccept(bool enabled) async {
    final raw = await _db.rpc(
      'set_store_auto_accept',
      params: {'p_enabled': enabled},
    );
    if (raw is Map && raw['ok'] == false) {
      throw Exception(raw['error']?.toString() ?? 'Could not update auto-accept.');
    }
    return enabled;
  }

  Future<InventoryPage> fetchInventoryPage({
    String search = '',
    InventoryFilter filter = InventoryFilter.all,
    int offset = 0,
    int limit = 20,
  }) async {
    final raw = await _db.rpc('store_list_inventory', params: {
      if (search.trim().isNotEmpty) 'p_search': search.trim(),
      'p_filter': filter.rpcKey,
      'p_offset': offset,
      'p_limit': limit,
    });
    if (raw is! Map) {
      return const InventoryPage(
        items: [],
        hasMore: false,
        summary: InventorySummary(),
      );
    }
    final map = Map<String, dynamic>.from(raw);
    final rawItems = map['items'] is List ? map['items'] as List : const [];
    final rawSummary = map['summary'] is Map
        ? Map<String, dynamic>.from(map['summary'] as Map)
        : const <String, dynamic>{};
    return InventoryPage(
      items: [
        for (final row in rawItems)
          if (row is Map) InventoryItem.fromMap(Map<String, dynamic>.from(row)),
      ],
      hasMore: map['has_more'] == true,
      summary: InventorySummary.fromMap(rawSummary),
    );
  }

  Future<({int stockQty, bool isAvailable})> updateInventory({
    required int productId,
    required int qty,
    bool add = false,
    bool? isAvailable,
  }) async {
    final raw = await _db.rpc('store_update_inventory', params: {
      'p_product_id': productId,
      'p_qty': qty,
      'p_add': add,
      'p_is_available': ?isAvailable,
    });
    if (raw is! Map) {
      return (stockQty: qty < 0 ? 0 : qty, isAvailable: isAvailable ?? qty > 0);
    }
    final nextQty = raw['stock_qty'] is num
        ? (raw['stock_qty'] as num).round()
        : int.tryParse(raw['stock_qty']?.toString() ?? '') ?? 0;
    return (stockQty: nextQty, isAvailable: raw['is_available'] == true);
  }

  Future<InventoryItem> createProduct({
    required String name,
    required num price,
    required int stockQty,
    String? category,
    String? unit,
    String? imageUrl,
    String? description,
  }) async {
    final raw = await _db.rpc('store_create_product', params: {
      'p_name': name.trim(),
      'p_price': price,
      'p_stock_qty': stockQty,
      if (category != null && category.trim().isNotEmpty) 'p_category': category.trim(),
      if (unit != null && unit.trim().isNotEmpty) 'p_unit': unit.trim(),
      if (imageUrl != null && imageUrl.trim().isNotEmpty) 'p_image_url': imageUrl.trim(),
      if (description != null && description.trim().isNotEmpty) 'p_description': description.trim(),
    });
    if (raw is! Map) {
      throw Exception('Could not create product.');
    }
    return InventoryItem.fromMap(Map<String, dynamic>.from(raw));
  }
}
