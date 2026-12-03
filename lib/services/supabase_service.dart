import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sheetal_stores/core/network/supabase_retry.dart';
import 'package:sheetal_stores/data/models/order.dart';

/// True only after [Supabase.initialize] has finished.
class SupabaseGate {
  static bool get ready {
    try {
      return Supabase.instance.isInitialized;
    } catch (_) {
      return false;
    }
  }
}

class SupabaseService {
  SupabaseService._();
  static final SupabaseService instance = SupabaseService._();

  SupabaseClient get _client => Supabase.instance.client;

  bool get isSignedIn {
    if (!SupabaseGate.ready) return false;
    try {
      return _client.auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  Future<T> _retry<T>(Future<T> Function() action, {int maxAttempts = 5}) {
    return withSupabaseRetry(action, maxAttempts: maxAttempts);
  }

  /// Fetches all orders for Admin view.
  Future<List<CustomerOrder>> fetchAdminOrders() async {
    if (!SupabaseGate.ready) return [];
    try {
      return await _retry(() async {
        final data = await _client
            .from('orders')
            .select()
            .order('created_at', ascending: false)
            .limit(200);

        final list = (data as List)
            .map((row) =>
                CustomerOrder.fromMap(Map<String, dynamic>.from(row as Map)))
            .toList();
        list.sort(_compareOrdersNewestFirst);
        return list;
      });
    } catch (e) {
      debugPrint('[Orders Error] Could not fetch admin orders: $e');
      return [];
    }
  }

  /// Updates status of an order (for Admin).
  Future<void> updateOrderStatus(String orderId, String newStatus) async {
    if (!SupabaseGate.ready) return;
    try {
      await _retry(() async {
        await _client.from('orders').update({
          'status': newStatus,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', orderId);
        debugPrint('[Orders] Updated order $orderId to status $newStatus');
      });
    } catch (e) {
      debugPrint('[Orders Error] Could not update order status: $e');
      rethrow;
    }
  }

  static int _compareOrdersNewestFirst(CustomerOrder a, CustomerOrder b) {
    final byTime = b.createdAt.compareTo(a.createdAt);
    if (byTime != 0) return byTime;
    if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
    return b.orderNumber.compareTo(a.orderNumber);
  }
}