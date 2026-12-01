import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/screens/order_detail_screen.dart';
import 'package:sheetal_stores/screens/orders_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.onOpenInventory});

  final VoidCallback? onOpenInventory;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportsSnapshot? _snapshot;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snap = await StoreScope.of(context).fetchReportsSnapshot();
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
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

  @override
  Widget build(BuildContext context) {
    final account = StoreScope.of(context).account;
    final snap = _snapshot;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          const Text(
            'Reports',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 2),
          Text(
            [
              if ((account?.warehouseCode ?? '').isNotEmpty) account!.warehouseCode,
              if ((account?.warehouseCity ?? '').isNotEmpty) account!.warehouseCity,
              'Live Store Sync',
            ].join(' • '),
            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
          ],
          if (_loading && snap == null)
            const Padding(
              padding: EdgeInsets.only(top: 64),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
            )
          else if (snap != null) ...[
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    icon: Icons.shopping_bag_rounded,
                    iconColor: AppColors.primary,
                    label: 'Orders Today',
                    value: '${snap.ordersToday}',
                    footer: snap.ordersDeltaPct != null
                        ? '${snap.ordersDeltaPct! >= 0 ? '+' : ''}${snap.ordersDeltaPct!.toStringAsFixed(1)}% vs yesterday'
                        : '${rupees(snap.revenueToday)} revenue',
                    footerColor: AppColors.online,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _KpiTile(
                    icon: Icons.schedule_rounded,
                    iconColor: AppColors.warning,
                    label: 'Preparing Orders',
                    value: '${snap.preparingCount}',
                    footer: '${snap.readyCount} Ready • ${snap.pickedUpCount} Picked up',
                    footerColor: AppColors.warning,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    icon: Icons.warning_amber_rounded,
                    iconColor: AppColors.danger,
                    label: 'Low / Out Stock',
                    value: '${snap.stockSummary.lowStock + snap.stockSummary.outOfStock}',
                    footer:
                        '${snap.stockSummary.lowStock} Low • ${snap.stockSummary.outOfStock} Out',
                    footerColor: AppColors.warning,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _KpiTile(
                    icon: Icons.check_circle_outline_rounded,
                    iconColor: AppColors.online,
                    label: 'Fulfillment Rate',
                    value: '${snap.fulfillmentRate.toStringAsFixed(1)}%',
                    footer: '${snap.deliveredToday} delivered today',
                    footerColor: AppColors.online,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniRosterTile(
                    title: 'Active Riders',
                    icon: Icons.two_wheeler_rounded,
                    active: snap.activeRiders,
                    total: snap.totalRiders,
                    pill1: '${snap.activeRiders} Active',
                    pill2: snap.pendingRiders > 0
                        ? '${snap.pendingRiders} Pending'
                        : '${(snap.totalRiders - snap.activeRiders).clamp(0, 999)} Offline',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MiniRosterTile(
                    title: 'Staff Data',
                    icon: Icons.groups_rounded,
                    active: snap.activeStaff,
                    total: snap.totalStaff,
                    pill1: '${snap.activeStaff} Active',
                    pill2: '${(snap.totalStaff - snap.activeStaff).clamp(0, 999)} Inactive',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Present Stock Data',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                            ),
                            Text(
                              '${snap.stockSummary.units} units • ${snap.stockSummary.inStock} In • ${snap.stockSummary.lowStock} Low • ${snap.stockSummary.outOfStock} Out',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        if (widget.onOpenInventory != null)
                          TextButton(
                            onPressed: widget.onOpenInventory,
                            child: const Text(
                              'Inventory →',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                      ],
                    ),
                    const Divider(height: 18),
                    for (final item in snap.stockPreview) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    'SKU-${item.productId}${item.category.isNotEmpty ? ' • ${item.category}' : ''}',
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${item.stockQty} pcs',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: !item.inStock
                                    ? AppColors.danger
                                    : item.isLowStock
                                        ? AppColors.warning
                                        : AppColors.online,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                !item.inStock
                                    ? 'Out'
                                    : item.isLowStock
                                        ? 'Low'
                                        : 'In Stock',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _HourlyOrdersCard(buckets: snap.ordersByHour),
            const SizedBox(height: 14),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Orders',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(title: const Text('All Orders')),
                                  body: const OrdersScreen(),
                                ),
                              ),
                            );
                          },
                          child: const Text(
                            'View all →',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    if (snap.recentOrders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'No recent orders yet.',
                          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                        ),
                      )
                    else
                      for (final order in snap.recentOrders)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => OrderDetailScreen(orderId: order.id, fallback: order),
                              ),
                            );
                          },
                          title: Text(
                            '#${order.orderNumber} • ${order.customerName}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          subtitle: Text(
                            '${order.itemSummary} • ${rupees(order.total)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: _statusColor(order.status),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              order.status.replaceAll('_', ' '),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Color _statusColor(String status) => switch (status.toLowerCase()) {
        'delivered' => AppColors.online,
        'out_for_delivery' => const Color(0xFF2563EB),
        'preparing' => AppColors.warning,
        'cancelled' => AppColors.danger,
        _ => AppColors.purple,
      };
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.footer,
    required this.footerColor,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String footer;
  final Color footerColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Icon(icon, color: iconColor, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              footer,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: footerColor,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniRosterTile extends StatelessWidget {
  const _MiniRosterTile({
    required this.title,
    required this.icon,
    required this.active,
    required this.total,
    required this.pill1,
    required this.pill2,
  });

  final String title;
  final IconData icon;
  final int active;
  final int total;
  final String pill1;
  final String pill2;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                Icon(icon, size: 18, color: AppColors.muted),
              ],
            ),
            const SizedBox(height: 8),
            RichText(
              text: TextSpan(
                style: const TextStyle(color: AppColors.ink),
                children: [
                  TextSpan(
                    text: '$active',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  TextSpan(
                    text: ' / $total',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _Tag(label: pill1, color: AppColors.online),
                _Tag(label: pill2, color: AppColors.muted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 10.5),
      ),
    );
  }
}

class _HourlyOrdersCard extends StatelessWidget {
  const _HourlyOrdersCard({required this.buckets});

  final List<HourlyOrderBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final peak = buckets.isEmpty
        ? null
        : buckets.reduce((a, b) => a.count >= b.count ? a : b);
    final total = buckets.fold<int>(0, (s, b) => s + b.count);
    final avg = buckets.isEmpty ? 0 : (total / buckets.length).round();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.access_time_rounded, size: 18),
                    SizedBox(width: 6),
                    Text(
                      'Orders per Hour',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                if (peak != null && peak.count > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${peak.shortLabel}: ${peak.count} orders',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 110,
              width: double.infinity,
              child: CustomPaint(painter: _HourlyChartPainter(buckets)),
            ),
            const SizedBox(height: 8),
            Text(
              peak != null && peak.count > 0
                  ? 'Peak: ${peak.count} orders at ${peak.shortLabel} • Avg: $avg/hr'
                  : 'No orders placed yet today.',
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HourlyChartPainter extends CustomPainter {
  _HourlyChartPainter(this.buckets);

  final List<HourlyOrderBucket> buckets;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    final maxCount = buckets.fold<int>(1, (m, b) => b.count > m ? b.count : m);
    final padX = 12.0;
    final chartH = size.height - 24;
    final stepX = buckets.length > 1
        ? (size.width - padX * 2) / (buckets.length - 1)
        : 0.0;

    final pts = <Offset>[];
    for (var i = 0; i < buckets.length; i++) {
      final x = padX + i * stepX;
      final y = chartH - (buckets[i].count / maxCount) * (chartH - 12);
      pts.add(Offset(x, y));
    }

    final fillPath = Path()..moveTo(pts.first.dx, chartH);
    for (final p in pts) {
      fillPath.lineTo(p.dx, p.dy);
    }
    fillPath
      ..lineTo(pts.last.dx, chartH)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primary.withValues(alpha: 0.25),
            AppColors.primary.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, chartH)),
    );

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      linePath.lineTo(pts[i].dx, pts[i].dy);
    }
    canvas.drawPath(
      linePath,
      Paint()
        ..color = AppColors.primary
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );

    final dotFill = Paint()..color = Colors.white;
    final dotStroke = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < pts.length; i++) {
      canvas.drawCircle(pts[i], 3.5, dotFill);
      canvas.drawCircle(pts[i], 3.5, dotStroke);
      if (i % 3 == 0 || i == pts.length - 1) {
        final tp = TextPainter(
          text: TextSpan(
            text: buckets[i].shortLabel,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(pts[i].dx - tp.width / 2, chartH + 6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HourlyChartPainter oldDelegate) =>
      oldDelegate.buckets != buckets;
}
