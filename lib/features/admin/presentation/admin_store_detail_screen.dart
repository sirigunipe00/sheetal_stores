import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/widgets/ice_cream_loader.dart';
import 'package:sheetal_stores/data/models/order.dart';
import 'package:sheetal_stores/data/models/warehouse.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin drill-down: riders + orders for one selected store.
class AdminStoreDetailScreen extends StatefulWidget {
  const AdminStoreDetailScreen({super.key, required this.warehouse});

  final Warehouse warehouse;

  @override
  State<AdminStoreDetailScreen> createState() => _AdminStoreDetailScreenState();
}

class _AdminStoreDetailScreenState extends State<AdminStoreDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<StoreRider> _riders = const [];
  List<CustomerOrder> _orders = const [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!SupabaseGate.ready) {
        throw Exception('Not connected');
      }
      final client = Supabase.instance.client;
      final whId = widget.warehouse.id;

      final ridersRaw = await client
          .from('drivers')
          .select(
            'id, full_name, phone, email, vehicle_number, vehicle_type, '
            'licence_number, pan_number, address, is_online, verification_status, '
            'rejection_reason, created_at',
          )
          .eq('warehouse_id', whId)
          .order('created_at', ascending: false);

      final ordersRaw = await client
          .from('orders')
          .select()
          .eq('warehouse_id', whId)
          .order('created_at', ascending: false)
          .limit(100);

      if (!mounted) return;
      setState(() {
        _riders = (ridersRaw as List)
            .whereType<Map>()
            .map((e) => StoreRider.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        _orders = (ordersRaw as List)
            .whereType<Map>()
            .map((e) => CustomerOrder.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.warehouse;
    return Scaffold(
      backgroundColor: const Color(0xFFFFF4FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppColors.royalPurple,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              w.name,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.royalPurple,
              ),
            ),
            Text(
              '${w.code} · ${w.isActive ? 'Active' : 'Inactive'}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.softMuted,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.softMuted,
          indicatorColor: AppColors.primary,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          tabs: [
            Tab(text: 'Riders (${_riders.length})'),
            Tab(text: 'Orders (${_orders.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: IceCreamLoader(label: 'Loading store…'))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _RidersTab(riders: _riders),
                    _OrdersTab(orders: _orders),
                  ],
                ),
    );
  }
}

class _RidersTab extends StatelessWidget {
  const _RidersTab({required this.riders});

  final List<StoreRider> riders;

  @override
  Widget build(BuildContext context) {
    if (riders.isEmpty) {
      return const Center(
        child: Text(
          'No riders registered for this store yet.',
          style: TextStyle(color: AppColors.softMuted, fontWeight: FontWeight.w600),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: riders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final r = riders[i];
        final statusColor = r.isApproved
            ? const Color(0xFF059669)
            : r.isRejected
                ? const Color(0xFFDC2626)
                : const Color(0xFFD97706);
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderPink),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  r.fullName.isNotEmpty ? r.fullName[0].toUpperCase() : 'R',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.fullName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppColors.deepInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (r.phone.isNotEmpty) r.phone,
                        if (r.vehicleNumber.isNotEmpty) r.vehicleNumber,
                        r.isOnline ? 'Online' : 'Offline',
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.softMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.verificationStatus.replaceAll('_', ' '),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OrdersTab extends StatelessWidget {
  const _OrdersTab({required this.orders});

  final List<CustomerOrder> orders;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return const Center(
        child: Text(
          'No orders for this store yet.',
          style: TextStyle(color: AppColors.softMuted, fontWeight: FontWeight.w600),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final o = orders[i];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderPink),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '#${o.orderNumber}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: AppColors.deepInk,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: o.statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      o.statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: o.statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${o.customerName} · ₹${o.total}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepInk,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                o.addressText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.softMuted),
              ),
            ],
          ),
        );
      },
    );
  }
}
