import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/screens/order_detail_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';

/// Finished orders for this store — date + status filters (store app only).
class OrdersHistoryScreen extends StatefulWidget {
  const OrdersHistoryScreen({super.key});

  @override
  State<OrdersHistoryScreen> createState() => _OrdersHistoryScreenState();
}

class _OrdersHistoryScreenState extends State<OrdersHistoryScreen> {
  final _scroll = ScrollController();
  List<StoreOrder> _orders = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;

  HistoryRange _range = HistoryRange.all;
  HistoryStatusFilter _status = HistoryStatusFilter.all;

  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loading || _loadingMore || !_hasMore) return;
    if (_scroll.position.extentAfter < 300) {
      _loadMore();
    }
  }

  Future<void> _setRange(HistoryRange range) async {
    if (range == _range) return;
    setState(() => _range = range);
    await _reload();
  }

  Future<void> _setStatus(HistoryStatusFilter status) async {
    if (status == _status) return;
    setState(() => _status = status);
    await _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await StoreScope.of(context).fetchOrdersHistoryPage(
        range: _range,
        statusFilter: _status,
        offset: 0,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _orders = page.rows;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = explainError(e);
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final page = await StoreScope.of(context).fetchOrdersHistoryPage(
        range: _range,
        statusFilter: _status,
        offset: _orders.length,
        limit: _pageSize,
      );
      if (!mounted) return;
      final seen = _orders.map((o) => o.id).toSet();
      setState(() {
        _orders = [
          ..._orders,
          ...page.rows.where((o) => !seen.contains(o.id)),
        ];
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _error = explainError(e);
      });
    }
  }

  String get _subtitle {
    final count = '${_orders.length}${_hasMore ? '+' : ''}';
    final status = _status == HistoryStatusFilter.all
        ? 'order'
        : _status.label.toLowerCase();
    final period = switch (_range) {
      HistoryRange.all => '',
      HistoryRange.today => ' · Today',
      HistoryRange.yesterday => ' · Yesterday',
      HistoryRange.last7Days => ' · Last 7 days',
      HistoryRange.thisMonth => ' · This month',
    };
    return '$count $status${_orders.length == 1 && !_hasMore ? '' : 's'}$period · Tap for timeline';
  }

  String get _emptyTitle {
    if (_status != HistoryStatusFilter.all || _range != HistoryRange.all) {
      return 'No matching orders';
    }
    return 'No order history yet';
  }

  String get _emptyBody {
    if (_status != HistoryStatusFilter.all || _range != HistoryRange.all) {
      return 'Try another date or status filter.';
    }
    return 'Completed, cancelled, and rejected orders for this store will appear here.';
  }

  @override
  Widget build(BuildContext context) {
    final filtersActive =
        _range != HistoryRange.all || _status != HistoryStatusFilter.all;

    return Scaffold(
      appBar: AppBar(title: const Text('Orders History')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _reload,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text(
              'Orders History',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(
              _subtitle,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < HistoryRange.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _FilterChip(
                      label: HistoryRange.values[i].label,
                      selected: _range == HistoryRange.values[i],
                      onTap: () => _setRange(HistoryRange.values[i]),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < HistoryStatusFilter.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _FilterChip(
                      label: HistoryStatusFilter.values[i].label,
                      selected: _status == HistoryStatusFilter.values[i],
                      onTap: () => _setStatus(HistoryStatusFilter.values[i]),
                    ),
                  ],
                ],
              ),
            ),
            if (filtersActive) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    setState(() {
                      _range = HistoryRange.all;
                      _status = HistoryStatusFilter.all;
                    });
                    await _reload();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text(
                    'Clear filters',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _reload,
                      child: const Text(
                        'Retry',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading && _orders.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 64),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (_orders.isEmpty)
              Material(
                color: Colors.white,
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        size: 46,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _emptyTitle,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _emptyBody,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              for (final order in _orders) ...[
                _HistoryOrderCard(
                  order: order,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => OrderDetailScreen(
                          orderId: order.id,
                          fallback: order,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (_hasMore)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: _loadingMore
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.primary,
                            ),
                          )
                        : OutlinedButton(
                            onPressed: _loadMore,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                            ),
                            child: const Text('Load more orders'),
                          ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.line,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : AppColors.plum,
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryOrderCard extends StatelessWidget {
  const _HistoryOrderCard({required this.order, required this.onTap});

  final StoreOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final itemsLine = order.items.isEmpty
        ? order.itemSummary
        : order.items
            .map((i) => i.quantity > 1 ? '${i.name} (${i.quantity})' : i.name)
            .join(', ');
    final when = order.deliveredAt ?? order.updatedAt ?? order.createdAt;
    final badge = _badgeFor(order);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'ID: ${order.orderNumber}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badge.color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                order.customerName,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF3E3B4A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${order.pieceCount} item(s) • $itemsLine',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _formatDateLine(when),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  Text(
                    rupees(order.total),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static ({String label, Color color}) _badgeFor(StoreOrder order) {
    final store = order.storeStatus.toLowerCase();
    final status = order.status.toLowerCase();
    if (store == 'rejected') {
      return (label: 'REJECTED', color: const Color(0xFFDC2626));
    }
    if (status == 'cancelled') {
      return (label: 'CANCELLED', color: const Color(0xFFEA580C));
    }
    if (status == 'delivered') {
      return (label: 'DELIVERED', color: const Color(0xFF0F8F7E));
    }
    return (
      label: status.toUpperCase(),
      color: AppColors.primary,
    );
  }

  static String _formatDateLine(DateTime t) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final local = t.toLocal();
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $suffix | ${local.day} ${months[local.month - 1]}';
  }
}
