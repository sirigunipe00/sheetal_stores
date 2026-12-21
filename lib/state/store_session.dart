import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sheetal_stores/core/auth_redirect.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/models/store_account.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/data/admin/admin_repository.dart';
import 'package:sheetal_stores/services/buzzer_service.dart';
import 'package:sheetal_stores/services/push_service.dart';
import 'package:sheetal_stores/services/store_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class StoreSession extends ChangeNotifier {
  StoreSession({StoreRepository? repository, BuzzerService? buzzer})
      : _repo = repository ?? StoreRepository(),
        _buzzer = buzzer ?? BuzzerService.instance;

  final StoreRepository _repo;
  final BuzzerService _buzzer;

  bool booting = true;
  bool busy = false;
  bool acting = false;
  bool isAdmin = false;
  String? error;
  String? userId;
  StoreAccount? account;
  List<StoreOrder> orders = const [];
  List<StoreOrder> deliveredToday = const [];
  List<StoreRider> riders = const [];
  int focusIncoming = 0;

  List<StoreRider> get approvedRiders =>
      riders.where((r) => r.isApproved).toList();

  List<StoreRider> get pendingRiders =>
      riders.where((r) => r.isPending).toList();

  StoreRider? riderById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final r in riders) {
      if (r.id == id) return r;
    }
    return null;
  }

  RealtimeChannel? _channel;
  Timer? _ticker;
  bool _dueBusy = false;
  DateTime? _lastDueCheck;
  final Set<String> _knownPending = {};

  SupabaseClient get _db => Supabase.instance.client;

  List<StoreOrder> get pending {
    final rows = orders.where((order) => order.needsResponse).toList()
      ..sort((a, b) => a.assignedAt.compareTo(b.assignedAt));
    return rows;
  }

  /// Orders still to pack come first (oldest first), then the rest newest first.
  List<StoreOrder> get active {
    final rows = orders.where((order) => order.isAcceptedOpen).toList()
      ..sort((a, b) {
        if (a.needsPacking != b.needsPacking) return a.needsPacking ? -1 : 1;
        return a.needsPacking
            ? a.createdAt.compareTo(b.createdAt)
            : b.createdAt.compareTo(a.createdAt);
      });
    return rows;
  }

  int get toPackCount => orders.where((order) => order.needsPacking).length;

  List<StoreOrder> get preparing {
    final rows = orders.where((order) => order.needsPacking).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return rows;
  }

  List<StoreOrder> get readyForPickup {
    final rows = orders
        .where((order) => order.isAcceptedOpen && order.isPacked && !order.isPickedUp)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rows;
  }

  List<StoreOrder> get outForDelivery {
    final rows = orders
        .where((order) => order.isAcceptedOpen && order.status.toLowerCase() == 'out_for_delivery')
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rows;
  }

  static const historyPageSize = 20;
  static const inventoryPageSize = 20;

  HistoryRange historyRange = HistoryRange.today;
  OrderStatusFilter ordersFilter = OrderStatusFilter.all;
  List<StoreOrder> history = const [];
  HistorySummary historySummary = const HistorySummary();
  bool historyHasMore = false;
  bool historyLoading = false;
  String? historyError;
  int _historyToken = 0;

  InventoryFilter inventoryFilter = InventoryFilter.all;
  String inventorySearch = '';
  List<InventoryItem> inventory = const [];
  InventorySummary inventorySummary = const InventorySummary();
  bool inventoryHasMore = false;
  bool inventoryLoading = false;
  String? inventoryError;
  int _inventoryToken = 0;
  final Set<int> _savingInventoryIds = {};

  bool isSavingInventory(int productId) => _savingInventoryIds.contains(productId);

  StoreOrder? findOrder(String id) {
    for (final order in orders) {
      if (order.id == id) return order;
    }
    for (final order in deliveredToday) {
      if (order.id == id) return order;
    }
    for (final order in history) {
      if (order.id == id) return order;
    }
    return null;
  }

  Future<void> setHistoryRange(HistoryRange range) async {
    if (range == historyRange && history.isNotEmpty) return;
    historyRange = range;
    history = const [];
    historyHasMore = false;
    historySummary = const HistorySummary();
    notifyListeners();
    await reloadHistory();
  }

  Future<void> setOrdersFilter(OrderStatusFilter filter) async {
    if (filter == ordersFilter && history.isNotEmpty) return;
    ordersFilter = filter;
    history = const [];
    historyHasMore = false;
    notifyListeners();
    await reloadHistory();
  }

  /// Reloads from the top, keeping as many rows as are already on screen.
  Future<void> reloadHistory() async {
    final warehouseId = account?.warehouseId;
    if (warehouseId == null || warehouseId.isEmpty) return;
    final token = ++_historyToken;
    final range = historyRange;
    final filter = ordersFilter;
    final keep = history.length > historyPageSize ? history.length : historyPageSize;
    historyLoading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.fetchStoreOrdersPage(
          warehouseId: warehouseId,
          statusFilter: filter,
          range: range,
          limit: keep,
        ),
        _repo.fetchHistorySummary(range),
      ]);
      if (token != _historyToken) return;
      final page = results[0] as HistoryPage;
      history = page.rows;
      historyHasMore = page.hasMore;
      historySummary = results[1] as HistorySummary;
      historyError = null;
    } catch (failure) {
      if (token != _historyToken) return;
      historyError = explainError(failure);
    } finally {
      if (token == _historyToken) {
        historyLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreHistory() async {
    final warehouseId = account?.warehouseId;
    if (warehouseId == null || historyLoading || !historyHasMore) return;
    final token = ++_historyToken;
    historyLoading = true;
    notifyListeners();
    try {
      final page = await _repo.fetchStoreOrdersPage(
        warehouseId: warehouseId,
        statusFilter: ordersFilter,
        range: historyRange,
        offset: history.length,
        limit: historyPageSize,
      );
      if (token != _historyToken) return;
      final seen = history.map((order) => order.id).toSet();
      history = [...history, ...page.rows.where((order) => !seen.contains(order.id))];
      historyHasMore = page.hasMore;
      historyError = null;
    } catch (failure) {
      if (token != _historyToken) return;
      historyError = explainError(failure);
    } finally {
      if (token == _historyToken) {
        historyLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setInventoryFilter(InventoryFilter filter) async {
    if (filter == inventoryFilter && inventory.isNotEmpty) return;
    inventoryFilter = filter;
    inventory = const [];
    inventoryHasMore = false;
    notifyListeners();
    await reloadInventory();
  }

  Future<void> setInventorySearch(String query) async {
    final trimmed = query.trim();
    if (trimmed == inventorySearch) return;
    inventorySearch = trimmed;
    inventory = const [];
    inventoryHasMore = false;
    notifyListeners();
    await reloadInventory();
  }

  Future<void> reloadInventory() async {
    if (account == null) return;
    final token = ++_inventoryToken;
    final filter = inventoryFilter;
    final search = inventorySearch;
    final keep = inventory.length > inventoryPageSize ? inventory.length : inventoryPageSize;
    inventoryLoading = true;
    notifyListeners();
    try {
      final page = await _repo.fetchInventoryPage(
        search: search,
        filter: filter,
        offset: 0,
        limit: keep,
      );
      if (token != _inventoryToken) return;
      inventory = page.items;
      inventoryHasMore = page.hasMore;
      inventorySummary = page.summary;
      inventoryError = null;
    } catch (failure) {
      if (token != _inventoryToken) return;
      inventoryError = explainError(failure);
    } finally {
      if (token == _inventoryToken) {
        inventoryLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreInventory() async {
    if (account == null || inventoryLoading || !inventoryHasMore) return;
    final token = ++_inventoryToken;
    inventoryLoading = true;
    notifyListeners();
    try {
      final page = await _repo.fetchInventoryPage(
        search: inventorySearch,
        filter: inventoryFilter,
        offset: inventory.length,
        limit: inventoryPageSize,
      );
      if (token != _inventoryToken) return;
      final seen = inventory.map((item) => item.productId).toSet();
      inventory = [
        ...inventory,
        ...page.items.where((item) => !seen.contains(item.productId)),
      ];
      inventoryHasMore = page.hasMore;
      inventorySummary = page.summary;
      inventoryError = null;
    } catch (failure) {
      if (token != _inventoryToken) return;
      inventoryError = explainError(failure);
    } finally {
      if (token == _inventoryToken) {
        inventoryLoading = false;
        notifyListeners();
      }
    }
  }

  Future<InventoryItem> updateStock({
    required InventoryItem item,
    required int qty,
    bool add = false,
    bool? isAvailable,
  }) async {
    _savingInventoryIds.add(item.productId);
    inventoryError = null;
    notifyListeners();
    try {
      final updated = await _repo.updateInventory(
        productId: item.productId,
        qty: qty,
        add: add,
        isAvailable: isAvailable,
      );
      final nextItem = item.copyWith(
        stockQty: updated.stockQty,
        isAvailable: updated.isAvailable,
        updatedAt: DateTime.now(),
      );
      final wasInStock = item.inStock;
      final nowInStock = nextItem.inStock;
      final deltaUnits = nextItem.stockQty - item.stockQty;
      final deltaInStock = (nowInStock ? 1 : 0) - (wasInStock ? 1 : 0);
      inventorySummary = InventorySummary(
        total: inventorySummary.total,
        inStock: (inventorySummary.inStock + deltaInStock).clamp(0, inventorySummary.total),
        outOfStock: (inventorySummary.outOfStock - deltaInStock).clamp(0, inventorySummary.total),
        units: (inventorySummary.units + deltaUnits) < 0 ? 0 : inventorySummary.units + deltaUnits,
      );
      final matchesFilter = switch (inventoryFilter) {
        InventoryFilter.all => true,
        InventoryFilter.inStock => nextItem.inStock,
        InventoryFilter.lowStock => nextItem.isLowStock,
        InventoryFilter.outOfStock => !nextItem.inStock,
      };
      if (matchesFilter) {
        inventory = [
          for (final row in inventory)
            if (row.productId == item.productId) nextItem else row,
        ];
      } else {
        inventory = inventory.where((row) => row.productId != item.productId).toList();
      }
      return nextItem;
    } catch (failure) {
      inventoryError = explainError(failure);
      rethrow;
    } finally {
      _savingInventoryIds.remove(item.productId);
      notifyListeners();
    }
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
    inventoryError = null;
    notifyListeners();
    try {
      final created = await _repo.createProduct(
        name: name,
        price: price,
        stockQty: stockQty,
        category: category,
        unit: unit,
        imageUrl: imageUrl,
        description: description,
        barcode: barcode,
      );
      await reloadInventory();
      return created;
    } catch (failure) {
      inventoryError = explainError(failure);
      notifyListeners();
      rethrow;
    }
  }

  Future<InventoryItem?> findProductByBarcode(String code) =>
      _repo.findProductByBarcode(code);

  bool get autoAccept => account?.autoAccept ?? false;

  void failBoot(Object failure) {
    error = explainError(failure);
    booting = false;
    notifyListeners();
  }

  /// Rebuild listeners without changing session data (e.g. password recovery UI).
  void refreshUi() => notifyListeners();

  Future<void> restore() async {
    try {
      final user = _db.auth.currentUser;
      userId = user?.id;
      if (userId != null) {
        // Password-recovery deep link creates a temporary session — do not
        // enter the store shell until a new password is saved.
        if (PasswordRecoveryGate.isActive) {
          return;
        }
        isAdmin = await AdminRepository().amIAdmin();
        account = await _repo.fetchAccount(userId!);
        if (isAdmin) {
          // Admin panel — no store_accounts row required.
        } else if (account != null) {
          await _enterStore();
        } else {
          await _db.auth.signOut();
          userId = null;
        }
      }
    } catch (failure) {
      error = explainError(failure);
    } finally {
      booting = false;
      notifyListeners();
    }
  }

  /// Clears the temporary recovery session and returns the app to Sign In.
  Future<void> endPasswordRecovery() async {
    PasswordRecoveryGate.markHandled();
    try {
      await _db.auth.signOut();
    } catch (_) {}
    userId = null;
    account = null;
    isAdmin = false;
    error = null;
    notifyListeners();
  }

  Future<void> login({required String email, required String password}) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final response = await _db.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      userId = response.user?.id;
      if (userId == null) throw Exception('Could not sign in.');
      PasswordRecoveryGate.markHandled();
      isAdmin = await AdminRepository().amIAdmin();
      account = await _repo.fetchAccount(userId!);
      if (isAdmin) {
        // Admin can sign in without a store assignment.
      } else if (account == null) {
        await _db.auth.signOut();
        userId = null;
        isAdmin = false;
        throw Exception('This login is not assigned to a store. Contact Sheetal Admin.');
      } else {
        await _enterStore();
      }
    } catch (failure) {
      error = explainError(failure);
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _leaveStore();
    await _db.auth.signOut();
    userId = null;
    account = null;
    isAdmin = false;
    orders = const [];
    deliveredToday = const [];
    _historyToken++;
    history = const [];
    historyHasMore = false;
    historyLoading = false;
    historyError = null;
    historySummary = const HistorySummary();
    historyRange = HistoryRange.today;
    ordersFilter = OrderStatusFilter.all;
    _inventoryToken++;
    inventory = const [];
    inventoryHasMore = false;
    inventoryLoading = false;
    inventoryError = null;
    inventorySummary = const InventorySummary();
    inventoryFilter = InventoryFilter.all;
    inventorySearch = '';
    _savingInventoryIds.clear();
    error = null;
    notifyListeners();
  }

  Future<void> refresh() async {
    final warehouseId = account?.warehouseId;
    if (warehouseId == null || warehouseId.isEmpty) return;
    try {
      final results = await Future.wait([
        _repo.fetchOpenOrders(warehouseId),
        _repo.fetchDeliveredToday(warehouseId),
        _repo.fetchStoreRiders().catchError((_) => riders),
      ]);
      _applyOrders(results[0] as List<StoreOrder>);
      deliveredToday = results[1] as List<StoreOrder>;
      riders = results[2] as List<StoreRider>;
      error = null;
    } catch (failure) {
      error = explainError(failure);
    }
    notifyListeners();
  }

  Future<List<StoreRider>> reloadRiders() async {
    final list = await _repo.fetchStoreRiders();
    riders = list;
    notifyListeners();
    return list;
  }

  Future<void> reviewRider({
    required String driverId,
    required String action,
    String? reason,
  }) async {
    await _repo.reviewRider(driverId: driverId, action: action, reason: reason);
    await reloadRiders();
  }

  Future<void> assignOrderDriver({
    required String orderId,
    required String driverId,
  }) async {
    acting = true;
    notifyListeners();
    try {
      await _repo.assignOrderDriver(orderId: orderId, driverId: driverId);
      await refresh();
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  Future<HistoryPage> fetchDeliveredOrdersPage({
    int offset = 0,
    int limit = 20,
  }) async {
    return fetchOrdersHistoryPage(
      range: HistoryRange.all,
      statusFilter: HistoryStatusFilter.delivered,
      offset: offset,
      limit: limit,
    );
  }

  Future<HistoryPage> fetchOrdersHistoryPage({
    required HistoryRange range,
    required HistoryStatusFilter statusFilter,
    int offset = 0,
    int limit = 20,
  }) async {
    final warehouseId = account?.warehouseId;
    if (warehouseId == null || warehouseId.isEmpty) {
      return const HistoryPage(rows: [], hasMore: false);
    }
    return _repo.fetchHistoryPage(
      warehouseId: warehouseId,
      range: range,
      statusFilter: statusFilter,
      offset: offset,
      limit: limit,
    );
  }

  Future<OrderExtras> fetchOrderExtras(String orderId) =>
      _repo.fetchOrderExtras(orderId);

  Future<List<StoreOrder>> fetchRiderOrders(String driverId) =>
      _repo.fetchRiderOrders(driverId);

  Future<List<RiderDocument>> fetchRiderDocuments(String driverId) =>
      _repo.fetchRiderDocuments(driverId);

  Future<StockLogEntry> logInwardStock({
    required int productId,
    required int qty,
    String source = 'Store Inward Scan',
  }) async {
    final entry = await _repo.logInwardStock(
      productId: productId,
      qty: qty,
      source: source,
    );
    unawaited(reloadInventory());
    return entry;
  }

  Future<List<StockLogEntry>> fetchStockLogs({int limit = 30}) =>
      _repo.fetchStockLogs(limit: limit);

  Future<List<TeamMember>> fetchTeamMembers() => _repo.fetchTeamMembers();

  Future<ReportsSnapshot> fetchReportsSnapshot() =>
      _repo.fetchReportsSnapshot();

  Future<StoreAnalytics> fetchAnalytics({int days = 7}) =>
      _repo.fetchAnalytics(days: days);

  Future<TopProductsReport> fetchTopProducts({
    int days = 30,
    String? category,
  }) =>
      _repo.fetchTopProducts(days: days, category: category);

  Future<String> accept(StoreOrder order) async {
    return _respond(order, 'accept');
  }

  Future<String> reject(StoreOrder order, String reason) async {
    return _respond(order, 'reject', reason: reason);
  }

  Future<String> markPacked(StoreOrder order) async {
    acting = true;
    error = null;
    notifyListeners();
    try {
      await _repo.markPacked(order.id);
      await refresh();
      unawaited(reloadInventory());
      return order.hasPartner
          ? 'Marked Ready & stock updated. Delivery partner can pick up now.'
          : 'Marked Ready & stock updated. Waiting for delivery partner.';
    } catch (failure) {
      error = explainError(failure);
      notifyListeners();
      rethrow;
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  Future<String> verifyPickupOtp({
    required String orderId,
    required String otp,
  }) async {
    acting = true;
    error = null;
    notifyListeners();
    try {
      await _repo.verifyPickupOtp(orderId: orderId, otp: otp);
      await refresh();
      return 'Pickup code verified. Order is out for delivery.';
    } catch (failure) {
      error = explainError(failure);
      notifyListeners();
      rethrow;
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  Future<void> setAutoAccept(bool enabled) async {
    final current = account;
    if (current == null) return;
    account = current.copyWith(autoAccept: enabled);
    notifyListeners();
    try {
      await _repo.setAutoAccept(enabled);
      if (enabled) unawaited(_processDue());
    } catch (failure) {
      account = current;
      error = explainError(failure);
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setWarehouseAvailable(bool enabled) async {
    final current = account;
    if (current == null) return;
    account = current.copyWith(warehouseAvailable: enabled);
    notifyListeners();
    try {
      await _repo.setWarehouseAvailable(enabled);
    } catch (failure) {
      account = current;
      error = explainError(failure);
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _enterStore() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    await refresh();
    unawaited(reloadHistory());
    unawaited(reloadInventory());
    final accountId = account?.id ?? userId;
    if (accountId != null && accountId.isNotEmpty) {
      unawaited(PushService.instance.syncToken(accountId));
    }
    _listen();
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_tick());
    });
  }

  Future<void> _leaveStore() async {
    _ticker?.cancel();
    _ticker = null;
    await _stopChannel();
    await _buzzer.stop();
    _knownPending.clear();
    try {
      await PushService.instance.clearToken();
    } catch (_) {}
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  /// Opens Preparing after a push / notification tap for a new store order.
  Future<void> handlePushOrder(
    String orderId, {
    bool forceIncoming = false,
  }) async {
    if (orderId.trim().isEmpty) return;
    if (forceIncoming) {
      focusIncoming++;
      notifyListeners();
    }
    await refresh();
  }

  void _listen() {
    final warehouseId = account?.warehouseId;
    if (warehouseId == null) return;
    unawaited(_stopChannel());
    final channel = _db.channel('store-orders-$warehouseId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'warehouse_id',
            value: warehouseId,
          ),
          callback: (_) {
            unawaited(refresh());
            unawaited(reloadHistory());
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'warehouses',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: warehouseId,
          ),
          callback: (payload) {
            final current = account;
            if (current == null) return;
            final autoAccept = payload.newRecord['auto_accept'] == true;
            final available = payload.newRecord['is_active'] != false;
            if (current.autoAccept == autoAccept &&
                current.warehouseAvailable == available) {
              return;
            }
            account = current.copyWith(
              autoAccept: autoAccept,
              warehouseAvailable: available,
            );
            notifyListeners();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'drivers',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'warehouse_id',
            value: warehouseId,
          ),
          callback: (payload) {
            unawaited(reloadRiders());
            final status =
                payload.newRecord['verification_status']?.toString().toLowerCase();
            if (status == 'pending_review') {
              unawaited(_buzzer.pingOnce());
            }
          },
        )
        .subscribe();
    _channel = channel;
  }

  Future<void> _stopChannel() async {
    final channel = _channel;
    _channel = null;
    if (channel == null) return;
    await _db.removeChannel(channel);
  }

  void _applyOrders(List<StoreOrder> next) {
    final incomingIds = next.where((order) => order.needsResponse).map((o) => o.id).toSet();
    final fresh = incomingIds.difference(_knownPending);
    orders = next;
    if (fresh.isNotEmpty && _knownPending.isNotEmpty) {
      focusIncoming++;
    }
    if (_knownPending.isEmpty && incomingIds.isNotEmpty) {
      focusIncoming++;
    }
    _knownPending
      ..clear()
      ..addAll(incomingIds);
    unawaited(_syncBuzzer());
  }

  Future<void> _tick() async {
    if (account == null) return;
    if (pending.isNotEmpty) notifyListeners();
    await _syncBuzzer();
    if (pending.any((order) => order.secondsRemaining() == 0)) {
      await _processDue();
    }
  }

  Future<void> _processDue() async {
    if (_dueBusy) return;
    final last = _lastDueCheck;
    if (last != null && DateTime.now().difference(last) < const Duration(seconds: 4)) {
      return;
    }
    _dueBusy = true;
    _lastDueCheck = DateTime.now();
    try {
      await _repo.processDue();
      // The server clock may already have moved the order; reload either way.
      await refresh();
    } catch (failure) {
      error = explainError(failure);
      notifyListeners();
    } finally {
      _dueBusy = false;
    }
  }

  Future<void> _syncBuzzer() async {
    if (pending.isEmpty) {
      await _buzzer.stop();
      unawaited(StoreOrderAlertService.instance.cancelAllOrderAlerts());
    } else {
      await _buzzer.start();
    }
  }

  Future<String> _respond(
    StoreOrder order,
    String action, {
    String? reason,
  }) async {
    acting = true;
    error = null;
    // Drop this order from pending immediately so the ticker cannot restart
    // the buzzer while Accept/Reject is still in flight.
    orders = [
      for (final row in orders)
        if (row.id == order.id)
          row.withStoreStatus(action == 'accept' ? 'accepted' : 'rejected')
        else
          row,
    ];
    notifyListeners();
    // Stop floor buzzer + system alert immediately (don't wait for refresh).
    await _buzzer.stop();
    await StoreOrderAlertService.instance.cancelOrderAlert(order.id);
    try {
      final result = await _repo.respond(
        orderId: order.id,
        action: action,
        reason: reason,
      );
      await refresh();
      // Refresh may leave other pending orders; sync only after that.
      await _syncBuzzer();
      if (pending.isEmpty) await _buzzer.stop();
      if (result.reassigned) {
        final name = result.newWarehouseName;
        return name == null || name.isEmpty
            ? 'Order moved to another store.'
            : 'Order moved to $name.';
      }
      if (result.rejected) return 'Order rejected.';
      return 'Order accepted. Moved to Preparing.';
    } catch (failure) {
      error = explainError(failure);
      await refresh();
      await _syncBuzzer();
      notifyListeners();
      rethrow;
    } finally {
      acting = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_leaveStore());
    super.dispose();
  }
}
