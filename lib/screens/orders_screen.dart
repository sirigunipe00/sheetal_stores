import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/screens/order_detail_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter > 400) return;
    StoreScope.of(context).loadMoreHistory();
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final range = session.historyRange;
    final statusFilter = session.ordersFilter;
    final rows = session.history;
    final firstLoad = session.historyLoading && rows.isEmpty;
    final countLabel = session.historyHasMore ? '${rows.length}+' : '${rows.length}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Orders',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1F1B24),
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Warehouse Dashboard • $countLabel Order${rows.length == 1 && !session.historyHasMore ? '' : 's'}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              _DateDropdown(
                range: range,
                onSelected: session.setHistoryRange,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (var i = 0; i < OrderStatusFilter.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _StatusFilterChip(
                  label: OrderStatusFilter.values[i].label,
                  selected: statusFilter == OrderStatusFilter.values[i],
                  onTap: () => session.setOrdersFilter(OrderStatusFilter.values[i]),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: session.reloadHistory,
            child: ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              itemCount: rows.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  if (session.historyError == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      session.historyError!,
                      style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
                    ),
                  );
                }
                if (index <= rows.length) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CompactOrderCard(order: rows[index - 1]),
                  );
                }
                if (firstLoad || session.historyLoading) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2.4),
                    ),
                  );
                }
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Center(
                      child: Text(
                        _emptyText(statusFilter, range),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                      ),
                    ),
                  );
                }
                if (session.historyHasMore) {
                  return Center(
                    child: TextButton(
                      onPressed: session.loadMoreHistory,
                      child: const Text('Load more'),
                    ),
                  );
                }
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text(
                      'No more orders',
                      style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  String _emptyText(OrderStatusFilter filter, HistoryRange range) {
    final period = switch (range) {
      HistoryRange.all => 'yet',
      HistoryRange.today => 'today',
      HistoryRange.yesterday => 'yesterday',
      HistoryRange.last7Days => 'in the last 7 days',
      HistoryRange.thisMonth => 'this month',
    };
    if (filter == OrderStatusFilter.all) {
      return 'No orders for this store $period.';
    }
    return 'No ${filter.label.toLowerCase()} orders $period.';
  }
}

class _DateDropdown extends StatelessWidget {
  const _DateDropdown({required this.range, required this.onSelected});

  final HistoryRange range;
  final ValueChanged<HistoryRange> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<HistoryRange>(
      onSelected: onSelected,
      initialValue: range,
      itemBuilder: (_) => [
        for (final option in HistoryRange.values)
          PopupMenuItem(
            value: option,
            child: Text(option.label, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.primary),
            const SizedBox(width: 6),
            Text(
              range.label,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppColors.plum,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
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
      color: selected ? const Color(0xFFEA6A1F) : const Color(0xFFECEEF2),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFF3A3642),
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactOrderCard extends StatelessWidget {
  const _CompactOrderCard({required this.order});

  final StoreOrder order;

  @override
  Widget build(BuildContext context) {
    final badge = _badgeFor(order);
    final pieceCount = order.pieceCount;
    final itemNames = order.items.map((i) => i.name).join(', ');
    final itemsLine = itemNames.isEmpty
        ? 'Ice cream order'
        : '$pieceCount item${pieceCount == 1 ? '' : 's'} • $itemNames';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 1,
      shadowColor: Colors.black.withValues(alpha: 0.06),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OrderDetailScreen(orderId: order.id, fallback: order),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Order ID #${order.orderNumber}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1F1B24),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: badge.color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          badge.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(badge.icon, size: 15, color: Colors.white),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Customer: ${order.customerName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF3E3A47),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                itemsLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF555061),
                  fontWeight: FontWeight.w500,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Total: ${rupees(order.total)}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF141118),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                placedAgo(order.createdAt),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ({String label, Color color, IconData icon}) _badgeFor(StoreOrder order) {
    final life = order.status.toLowerCase();
    if (order.storeStatus.toLowerCase() == 'rejected') {
      return (label: 'Rejected', color: AppColors.danger, icon: Icons.cancel_outlined);
    }
    if (life == 'cancelled') {
      return (label: 'Cancelled', color: AppColors.danger, icon: Icons.cancel_outlined);
    }
    if (life == 'delivered') {
      return (label: 'Delivered', color: AppColors.online, icon: Icons.check_circle_outline_rounded);
    }
    if (life == 'out_for_delivery') {
      return (label: 'Out for delivery', color: AppColors.primary, icon: Icons.two_wheeler_rounded);
    }
    if (order.needsResponse) {
      return (label: 'Pending', color: const Color(0xFFEA6A1F), icon: Icons.schedule_rounded);
    }
    if (order.needsPacking) {
      return (label: 'Preparing', color: const Color(0xFF1D74D8), icon: Icons.inventory_2_outlined);
    }
    return (label: 'Ready', color: const Color(0xFF7C3AED), icon: Icons.check_box_outlined);
  }
}
