import 'package:sheetal_stores/models/store_order.dart';

enum HistoryRange { all, today, yesterday, last7Days, thisMonth }

enum OrderStatusFilter {
  all,
  pending,
  preparing,
  ready,
  outForDelivery,
  delivered,
  cancelled,
  rejected,
}

/// Finished-order filters used on store Orders History.
enum HistoryStatusFilter { all, delivered, cancelled, rejected }

extension OrderStatusFilterX on OrderStatusFilter {
  String get label => switch (this) {
        OrderStatusFilter.all => 'All',
        OrderStatusFilter.pending => 'Pending',
        OrderStatusFilter.preparing => 'Preparing',
        OrderStatusFilter.ready => 'Ready',
        OrderStatusFilter.outForDelivery => 'Out for delivery',
        OrderStatusFilter.delivered => 'Delivered',
        OrderStatusFilter.cancelled => 'Cancelled',
        OrderStatusFilter.rejected => 'Rejected',
      };
}

extension HistoryStatusFilterX on HistoryStatusFilter {
  String get label => switch (this) {
        HistoryStatusFilter.all => 'All',
        HistoryStatusFilter.delivered => 'Delivered',
        HistoryStatusFilter.cancelled => 'Cancelled',
        HistoryStatusFilter.rejected => 'Rejected',
      };
}

extension HistoryRangeX on HistoryRange {
  String get label => switch (this) {
        HistoryRange.all => 'All',
        HistoryRange.today => 'Today',
        HistoryRange.yesterday => 'Yesterday',
        HistoryRange.last7Days => 'Last 7 Days',
        HistoryRange.thisMonth => 'This Month',
      };

  /// Local-day bounds `[from, to)`; null means unbounded.
  ({DateTime? from, DateTime? to}) bounds([DateTime? now]) {
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);
    return switch (this) {
      HistoryRange.all => (from: null, to: null),
      HistoryRange.today => (from: today, to: today.add(const Duration(days: 1))),
      HistoryRange.yesterday => (
          from: today.subtract(const Duration(days: 1)),
          to: today,
        ),
      HistoryRange.last7Days => (
          from: today.subtract(const Duration(days: 6)),
          to: today.add(const Duration(days: 1)),
        ),
      HistoryRange.thisMonth => (
          from: DateTime(today.year, today.month, 1),
          to: today.add(const Duration(days: 1)),
        ),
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
