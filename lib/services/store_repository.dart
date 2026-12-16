import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/models/store_account.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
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
      case OrderStatusFilter.cancelled:
        query = query.eq('status', 'cancelled');
      case OrderStatusFilter.rejected:
        query = query.eq('store_status', 'rejected');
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
    HistoryStatusFilter statusFilter = HistoryStatusFilter.all,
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
      case HistoryStatusFilter.all:
        query = query.or(
          'store_status.eq.rejected,'
          'and(store_status.eq.accepted,status.in.(delivered,cancelled))',
        );
      case HistoryStatusFilter.delivered:
        query = query.eq('store_status', 'accepted').eq('status', 'delivered');
      case HistoryStatusFilter.cancelled:
        query = query.eq('status', 'cancelled');
      case HistoryStatusFilter.rejected:
        query = query.eq('store_status', 'rejected');
    }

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

  Future<void> verifyPickupOtp({required String orderId, required String otp}) async {
    await _db.rpc('store_verify_pickup_otp', params: {'p_order_id': orderId, 'p_otp': otp});
  }

  /// Orders past 60 seconds: auto-accepted (if enabled) or cancelled for the customer.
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

  /// Store owner toggle — same `warehouses.is_active` as admin Active/Inactive.
  Future<bool> setWarehouseAvailable(bool enabled) async {
    final raw = await _db.rpc(
      'set_store_available',
      params: {'p_enabled': enabled},
    );
    if (raw is Map && raw['ok'] == false) {
      throw Exception(
        raw['error']?.toString() ?? 'Could not update store availability.',
      );
    }
    return enabled;
  }

  /// Persist / clear the device FCM token used for killed-app order pushes.
  Future<void> saveFcmToken(String? token) async {
    await _db.rpc('store_save_fcm_token', params: {'p_token': token});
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
    String? barcode,
  }) async {
    final raw = await _db.rpc('store_create_product', params: {
      'p_name': name.trim(),
      'p_price': price,
      'p_stock_qty': stockQty,
      if (category != null && category.trim().isNotEmpty) 'p_category': category.trim(),
      if (unit != null && unit.trim().isNotEmpty) 'p_unit': unit.trim(),
      if (imageUrl != null && imageUrl.trim().isNotEmpty) 'p_image_url': imageUrl.trim(),
      if (description != null && description.trim().isNotEmpty) 'p_description': description.trim(),
      if (barcode != null && barcode.trim().isNotEmpty) 'p_barcode': barcode.trim(),
    });
    if (raw is! Map) {
      throw Exception('Could not create product.');
    }
    return InventoryItem.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<InventoryItem?> findProductByBarcode(String code) async {
    final raw = await _db.rpc(
      'store_find_product_by_barcode',
      params: {'p_code': code.trim()},
    );
    if (raw is! Map) return null;
    return InventoryItem.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<List<StoreRider>> fetchStoreRiders() async {
    final raw = await _db.rpc('store_list_riders');
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) StoreRider.fromMap(Map<String, dynamic>.from(row)),
    ];
  }

  Future<void> reviewRider({
    required String driverId,
    required String action,
    String? reason,
  }) async {
    await _db.rpc('store_review_rider', params: {
      'p_driver_id': driverId,
      'p_action': action,
      if (reason != null && reason.trim().isNotEmpty) 'p_reason': reason.trim(),
    });
  }

  Future<void> assignOrderDriver({
    required String orderId,
    required String driverId,
  }) async {
    await _db.rpc('store_assign_order_driver', params: {
      'p_order_id': orderId,
      'p_driver_id': driverId,
    });
  }

  Future<List<RiderDocument>> fetchRiderDocuments(String driverId) async {
    Object? rpcError;
    try {
      final raw = await _db.rpc(
        'store_rider_documents',
        params: {'p_driver_id': driverId},
      );
      if (raw is List) {
        return [
          for (final row in raw)
            if (row is Map)
              RiderDocument.fromMap(Map<String, dynamic>.from(row)),
        ];
      }
    } catch (e) {
      rpcError = e;
    }
    try {
      final rows = await _db
          .from('driver_documents')
          .select('doc_type, file_name, public_url, storage_path, created_at')
          .eq('driver_id', driverId)
          .order('created_at', ascending: false);
      return [
        for (final row in rows as List)
          if (row is Map) RiderDocument.fromMap(Map<String, dynamic>.from(row)),
      ];
    } catch (e) {
      throw Exception(
        'Could not load KYC documents: ${rpcError ?? e}',
      );
    }
  }

  Future<List<StoreOrder>> fetchRiderOrders(
    String driverId, {
    int limit = 30,
  }) async {
    final raw = await _db.rpc('store_rider_orders', params: {
      'p_driver_id': driverId,
      'p_limit': limit,
    });
    if (raw is! List) return const [];
    return _asOrders(raw);
  }

  Future<OrderExtras> fetchOrderExtras(String orderId) async {
    final raw = await _db.rpc('store_order_extras', params: {'p_order_id': orderId});
    if (raw is! Map) {
      throw Exception('Could not load order details.');
    }
    return OrderExtras.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<StockLogEntry> logInwardStock({
    required int productId,
    required int qty,
    String source = 'Store Inward Scan',
  }) async {
    final raw = await _db.rpc('store_log_inward_stock', params: {
      'p_product_id': productId,
      'p_qty': qty,
      'p_source': source,
    });
    if (raw is! Map) {
      throw Exception('Could not log inward stock.');
    }
    return StockLogEntry.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<List<StockLogEntry>> fetchStockLogs({int limit = 30}) async {
    final raw = await _db.rpc('store_list_stock_logs', params: {
      'p_limit': limit,
    });
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) StockLogEntry.fromMap(Map<String, dynamic>.from(row)),
    ];
  }

  Future<List<TeamMember>> fetchTeamMembers() async {
    final raw = await _db.rpc('store_team_members');
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) TeamMember.fromMap(Map<String, dynamic>.from(row)),
    ];
  }

  Future<ReportsSnapshot> fetchReportsSnapshot() async {
    final raw = await _db.rpc('store_reports_snapshot');
    if (raw is! Map) {
      throw Exception('Could not load reports.');
    }
    return ReportsSnapshot.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<StoreAnalytics> fetchAnalytics({int days = 7}) async {
    final raw = await _db.rpc('store_analytics', params: {'p_days': days});
    if (raw is! Map) {
      throw Exception('Could not load analytics.');
    }
    return StoreAnalytics.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<TopProductsReport> fetchTopProducts({
    int days = 30,
    String? category,
  }) async {
    final raw = await _db.rpc('store_top_products', params: {
      'p_days': days,
      if (category != null && category.trim().isNotEmpty)
        'p_category': category.trim(),
    });
    if (raw is! Map) {
      return const TopProductsReport(
        totalUnits: 0,
        totalRevenue: 0,
        categories: [],
        items: [],
      );
    }
    return TopProductsReport.fromMap(Map<String, dynamic>.from(raw));
  }
}
