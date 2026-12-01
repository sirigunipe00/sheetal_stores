import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/state/store_scope.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _days = 7;
  int? _selectedBarIndex;
  StoreAnalytics? _data;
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
      final result = await StoreScope.of(context).fetchAnalytics(days: _days);
      if (!mounted) return;
      setState(() {
        _data = result;
        _selectedBarIndex = result.dailyTrend.isNotEmpty ? result.dailyTrend.length - 1 : null;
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
    final data = _data;
    final store = StoreScope.of(context).account?.warehouseName ?? 'Store';

    return Scaffold(
      appBar: AppBar(title: const Text('Analytics')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text(
              'Analytics',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(
              '$store • Live Database Metrics',
              style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final option in const [(1, 'Today'), (7, 'Last 7 days'), (30, 'Last 30 days')])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        option.$2,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _days == option.$1 ? Colors.white : AppColors.ink,
                        ),
                      ),
                      selected: _days == option.$1,
                      selectedColor: AppColors.primary,
                      backgroundColor: Colors.white,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _days = option.$1);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700))
            else if (_loading && data == null)
              const Padding(
                padding: EdgeInsets.only(top: 64),
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
              )
            else if (data != null) ...[
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Total Revenue',
                      value: rupees(data.totalRevenue),
                      deltaPct: data.revenueDeltaPct,
                      icon: Icons.trending_up_rounded,
                      iconColor: AppColors.online,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      title: 'Avg Order Value',
                      value: rupees(data.avgOrderValue),
                      deltaPct: data.aovDeltaPct,
                      icon: Icons.currency_rupee_rounded,
                      iconColor: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Fulfillment Rate',
                      value: '${data.fulfillmentRate.toStringAsFixed(1)}%',
                      subtitle: '${data.deliveredOrders} of ${data.totalOrders} delivered',
                      icon: Icons.check_circle_rounded,
                      iconColor: AppColors.online,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      title: 'Total Orders',
                      value: '${data.totalOrders}',
                      subtitle:
                          '${data.cancelledOrders} cancelled • ${data.rejectedOrders} rejected',
                      icon: Icons.receipt_long_rounded,
                      iconColor: AppColors.purple,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _OrdersTrendCard(
                points: data.dailyTrend,
                selectedIndex: _selectedBarIndex,
                onSelect: (i) => setState(() => _selectedBarIndex = i),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.iconColor,
    this.deltaPct,
    this.subtitle,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color iconColor;
  final double? deltaPct;
  final String? subtitle;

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
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                Icon(icon, size: 18, color: iconColor),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            if (deltaPct != null)
              Text(
                '${deltaPct! >= 0 ? '↑' : '↓'} ${deltaPct!.abs().toStringAsFixed(1)}% vs last period',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: deltaPct! >= 0 ? AppColors.online : AppColors.danger,
                ),
              )
            else if (subtitle != null)
              Text(
                subtitle!,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              )
            else
              const Text(
                'Current period',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrdersTrendCard extends StatelessWidget {
  const _OrdersTrendCard({
    required this.points,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<DailyOrderPoint> points;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final visible = points.length > 7 ? points.sublist(points.length - 7) : points;
    final maxOrders = visible.fold<int>(1, (m, p) => p.orders > m ? p.orders : m);
    final peak = visible.isEmpty
        ? null
        : visible.reduce((a, b) => a.orders >= b.orders ? a : b);
    final selIdx = selectedIndex != null && selectedIndex! < visible.length
        ? selectedIndex!
        : (visible.isNotEmpty ? visible.length - 1 : 0);
    final selected = visible.isNotEmpty ? visible[selIdx] : null;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Orders Trend',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                Text(
                  'Daily',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < visible.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onSelect(i),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${visible[i].orders}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: i == selIdx ? AppColors.primary : AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 26,
                              height: (visible[i].orders / maxOrders * 96).clamp(8.0, 96.0),
                              decoration: BoxDecoration(
                                color: i == selIdx
                                    ? AppColors.primary
                                    : AppColors.primary.withValues(alpha: 0.45),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(8),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_weekdays[visible[i].day.weekday - 1]} ${visible[i].day.day}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (selected != null && peak != null) ...[
              const SizedBox(height: 12),
              Text(
                'Selected: ${_weekdays[selected.day.weekday - 1]} ${selected.day.day} (${selected.orders} orders • ${rupees(selected.revenue)}) • Peak: ${peak.orders} orders',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
