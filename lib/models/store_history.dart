import 'package:sheetal_stores/models/store_order.dart';

enum HistoryRange { today, yesterday, all }

enum OrderStatusFilter { all, pending, preparing, ready, outForDelivery, delivered }

extension OrderStatusFilterX on OrderStatusFilter {
  String get label => switch (this) {
        OrderStatusFilter.all => 'All',
        OrderStatusFilter.pending => 'Pending',
        OrderStatusFilter.preparing => 'Preparing',
        OrderStatusFilter.ready => 'Ready',
        OrderStatusFilter.outForDelivery => 'Out for delivery',
        OrderStatusFilter.delivered => 'Delivered',
      };
}

extension HistoryRangeX on HistoryRange {
  String get label => switch (this) {
        HistoryRange.today => 'Today',
        HistoryRange.yesterday => 'Yesterday',
        HistoryRange.all => 'All',
      };

  /// Local-day bounds `[from, to)`; null means unbounded.
  ({DateTime? from, DateTime? to}) bounds([DateTime? now]) {
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);
    return switch (this) {
      HistoryRange.today => (from: today, to: today.add(const Duration(days: 1))),
      HistoryRange.yesterday => (from: today.subtract(const Duration(days: 1)), to: today),
      HistoryRange.all => (from: null, to: null),
    };
  }
}

class HistorySummary {
  const HistorySummary({
    this.orders = 0,
    this.delivered = 0,
    this.rejected = 0,
    this.sales = 0,
  });

  final int orders;
  final int delivered;
  final int rejected;
  final int sales;

  factory HistorySummary.fromMap(Map<String, dynamic> map) {
    int read(String key) {
      final value = map[key];
      if (value is num) return value.round();
      return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
    }

    return HistorySummary(
      orders: read('orders'),
      delivered: read('delivered'),
      rejected: read('rejected'),
      sales: read('sales'),
    );
  }
}

class HistoryPage {
  const HistoryPage({required this.rows, required this.hasMore});

  final List<StoreOrder> rows;
  final bool hasMore;
}
