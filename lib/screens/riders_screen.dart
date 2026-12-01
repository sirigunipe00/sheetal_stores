import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/screens/order_detail_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:url_launcher/url_launcher.dart';

enum _RiderFilter { approved, pending, active, inactive }

class RidersScreen extends StatefulWidget {
  const RidersScreen({super.key, this.initialPending = false});

  final bool initialPending;

  @override
  State<RidersScreen> createState() => _RidersScreenState();
}

class _RidersScreenState extends State<RidersScreen> {
  late _RiderFilter _filter = widget.initialPending
      ? _RiderFilter.pending
      : _RiderFilter.approved;
  bool _loading = true;
  bool _acting = false;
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
      await StoreScope.of(context).reloadRiders();
    } catch (e) {
      if (mounted) _error = explainError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _review(StoreRider rider, String action) async {
    setState(() => _acting = true);
    try {
      await StoreScope.of(
        context,
      ).reviewRider(driverId: rider.id, action: action);
      if (!mounted) return;
      final label = switch (action) {
        'approve' => '${rider.fullName} approved for this store.',
        'reject' => '${rider.fullName} rejected.',
        _ => '${rider.fullName} status updated.',
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(label)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(explainError(e))));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final all = session.riders;
    final approved = all.where((r) => r.isApproved).toList();
    final pending = all.where((r) => r.isPending).toList();
    final active = approved.where((r) => r.isOnline).toList();
    final inactive = approved.where((r) => !r.isOnline).toList();
    final storeCode = session.account?.warehouseCode ?? '';

    final visible = switch (_filter) {
      _RiderFilter.approved => approved,
      _RiderFilter.pending => pending,
      _RiderFilter.active => active,
      _RiderFilter.inactive => inactive,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Riders Data')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text(
              'Riders Data',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(
              '${active.length} Active • ${inactive.length} Inactive • ${approved.length} Approved${pending.isNotEmpty ? ' • ${pending.length} Pending Approval' : ''}',
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    value: '${approved.length}',
                    label: 'Approved Riders',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    value: '${active.length}',
                    label: 'Active Riders',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    value: '${pending.length}',
                    label: 'Pending',
                    highlight: pending.isNotEmpty,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'Approved (${approved.length})',
                    selected: _filter == _RiderFilter.approved,
                    onTap: () =>
                        setState(() => _filter = _RiderFilter.approved),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Pending Approval (${pending.length})',
                    selected: _filter == _RiderFilter.pending,
                    highlight: pending.isNotEmpty,
                    onTap: () => setState(() => _filter = _RiderFilter.pending),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Active (${active.length})',
                    selected: _filter == _RiderFilter.active,
                    onTap: () => setState(() => _filter = _RiderFilter.active),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Inactive (${inactive.length})',
                    selected: _filter == _RiderFilter.inactive,
                    onTap: () =>
                        setState(() => _filter = _RiderFilter.inactive),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading && all.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 56),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (visible.isEmpty)
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.two_wheeler_rounded,
                        size: 44,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _filter == _RiderFilter.pending
                            ? 'No riders waiting for approval'
                            : 'No riders in this list',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Riders who select this store during registration appear under Pending Approval until you approve them.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final rider in visible) ...[
                _RiderCard(
                  rider: rider,
                  storeCode: storeCode,
                  acting: _acting,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => RiderDetailScreen(rider: rider),
                      ),
                    );
                  },
                  onApprove: rider.isPending
                      ? () => _review(rider, 'approve')
                      : null,
                  onReject: rider.isPending
                      ? () => _review(rider, 'reject')
                      : null,
                  onToggleOnline: rider.isApproved
                      ? () => _review(rider, 'toggle_online')
                      : null,
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _RiderCard extends StatelessWidget {
  const _RiderCard({
    required this.rider,
    required this.storeCode,
    required this.acting,
    required this.onTap,
    this.onApprove,
    this.onReject,
    this.onToggleOnline,
  });

  final StoreRider rider;
  final String storeCode;
  final bool acting;
  final VoidCallback onTap;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onToggleOnline;

  @override
  Widget build(BuildContext context) {
    final badgeColor = rider.isPending
        ? AppColors.warning
        : rider.isOnline
        ? AppColors.online
        : AppColors.muted;
    final badgeText = rider.isPending
        ? 'Pending Approval'
        : rider.isOnline
        ? 'Active •'
        : 'Inactive';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rider.fullName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (rider.phone.isNotEmpty) rider.phone,
                            if (rider.email.isNotEmpty) rider.email,
                          ].join(' • '),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: badgeColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: badgeColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.two_wheeler_rounded,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    rider.vehicleNumber.isNotEmpty
                        ? 'Vehicle: ${rider.vehicleNumber}'
                        : 'Vehicle: ${rider.vehicleType}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                rider.activeOrderNumber != null
                    ? 'Active Order: #${rider.activeOrderNumber} • ${rider.deliveriesToday} deliveries today'
                    : 'Available at Store • ${rider.deliveriesToday} deliveries today • ${rider.totalDeliveries} total',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      storeCode.isNotEmpty
                          ? 'Store: $storeCode'
                          : 'Tap to view orders',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onReject != null) ...[
                    OutlinedButton(
                      onPressed: acting ? null : onReject,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        foregroundColor: AppColors.danger,
                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      child: const Text(
                        'Reject',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (onApprove != null)
                    FilledButton(
                      onPressed: acting ? null : onApprove,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        backgroundColor: AppColors.online,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                      child: const Text(
                        'Approve',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  if (onToggleOnline != null)
                    OutlinedButton(
                      onPressed: acting ? null : onToggleOnline,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      child: Text(
                        rider.isOnline ? 'Set Inactive' : 'Set Active',
                        style: const TextStyle(fontWeight: FontWeight.w800),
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
}

class RiderDetailScreen extends StatefulWidget {
  const RiderDetailScreen({super.key, required this.rider});

  final StoreRider rider;

  @override
  State<RiderDetailScreen> createState() => _RiderDetailScreenState();
}

class _RiderDetailScreenState extends State<RiderDetailScreen> {
  List<StoreOrder> _orders = const [];
  List<RiderDocument> _documents = const [];
  bool _loading = true;
  bool _acting = false;
  String? _error;
  String? _docError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _docError = null;
    });
    final session = StoreScope.of(context);
    List<RiderDocument> docs = const [];
    List<StoreOrder> orders = const [];
    String? docError;
    String? orderError;
    try {
      docs = await session.fetchRiderDocuments(widget.rider.id);
    } catch (e) {
      docError = explainError(e);
    }
    try {
      orders = await session.fetchRiderOrders(widget.rider.id);
    } catch (e) {
      orderError = explainError(e);
    }
    if (!mounted) return;
    setState(() {
      _documents = docs;
      _orders = orders;
      _docError = docError;
      _error = orderError;
      _loading = false;
    });
  }

  Future<void> _review(String action) async {
    setState(() => _acting = true);
    try {
      final session = StoreScope.of(context);
      await session.reviewRider(driverId: widget.rider.id, action: action);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == 'approve'
                ? '${widget.rider.fullName} approved! They can now log in with email & password.'
                : '${widget.rider.fullName} rejected.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(explainError(e))));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  void _openDocPreview(RiderDocument doc) {
    if (doc.publicUrl.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  doc.publicUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Could not load document image.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 12,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      doc.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final r = session.riderById(widget.rider.id) ?? widget.rider;
    return Scaffold(
      appBar: AppBar(title: Text(r.fullName)),
      bottomNavigationBar: r.isPending
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFEDE4EB))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _acting ? null : () => _review('reject'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text(
                          'Reject',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _acting ? null : () => _review('approve'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.online,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text(
                          'Approve Partner',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.12,
                          ),
                          child: Text(
                            r.fullName.isNotEmpty
                                ? r.fullName[0].toUpperCase()
                                : 'R',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primary,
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
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                r.isApproved
                                    ? (r.isOnline
                                          ? 'Approved • Online'
                                          : 'Approved • Offline')
                                    : 'Status: ${r.verificationStatus}',
                                style: TextStyle(
                                  color: r.isPending
                                      ? AppColors.warning
                                      : r.isOnline
                                      ? AppColors.online
                                      : AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (r.phone.isNotEmpty)
                          IconButton(
                            onPressed: () =>
                                launchUrl(Uri.parse('tel:${r.phone}')),
                            icon: const Icon(
                              Icons.call_rounded,
                              color: AppColors.online,
                            ),
                          ),
                      ],
                    ),
                    const Divider(height: 24),
                    _DetailRow(
                      label: 'Phone',
                      value: r.phone.isEmpty ? '—' : r.phone,
                    ),
                    _DetailRow(
                      label: 'Email',
                      value: r.email.isEmpty ? '—' : r.email,
                    ),
                    _DetailRow(
                      label: 'Vehicle',
                      value: r.vehicleNumber.isNotEmpty
                          ? '${r.vehicleType.toUpperCase()} · ${r.vehicleNumber}'
                          : r.vehicleType.toUpperCase(),
                    ),
                    if (r.licenceNumber.isNotEmpty)
                      _DetailRow(
                        label: 'Driving Licence',
                        value: r.licenceNumber,
                      ),
                    if (r.panNumber.isNotEmpty)
                      _DetailRow(label: 'PAN Card', value: r.panNumber),
                    if (r.address.isNotEmpty)
                      _DetailRow(label: 'Area', value: r.address),
                    _DetailRow(
                      label: 'Deliveries',
                      value:
                          '${r.deliveriesToday} today · ${r.totalDeliveries} total',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'KYC Documents (${_documents.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            if (_loading && _documents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (_docError != null)
              Material(
                color: Colors.white,
                borderRadius: const BorderRadius.all(Radius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _docError!,
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            else if (_documents.isEmpty)
              const Material(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(16)),
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No KYC documents uploaded yet.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            else
              for (final doc in _documents) ...[
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openDocPreview(doc),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: doc.publicUrl.isNotEmpty
                                ? Image.network(
                                    doc.publicUrl,
                                    width: 58,
                                    height: 58,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 58,
                                      height: 58,
                                      color: const Color(0xFFF3EAF0),
                                      child: const Icon(
                                        Icons.description_outlined,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  )
                                : Container(
                                    width: 58,
                                    height: 58,
                                    color: const Color(0xFFF3EAF0),
                                    child: const Icon(
                                      Icons.description_outlined,
                                      color: AppColors.primary,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  doc.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                  ),
                                ),
                                if (doc.fileName.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    doc.fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.open_in_full_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            if (r.isApproved) ...[
              const SizedBox(height: 14),
              Text(
                'Orders handled by ${r.fullName} (${_orders.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                )
              else if (_orders.isEmpty)
                const Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'No orders assigned to this rider yet.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else
                for (final order in _orders) ...[
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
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
                      title: Text(
                        '#${order.orderNumber} • ${order.customerName}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${order.itemSummary}\n${formatWhen(order.createdAt)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            rupees(order.total),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            order.status.replaceAll('_', ' ').toUpperCase(),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    this.highlight = false,
  });

  final String value;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: highlight ? AppColors.warning : AppColors.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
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
    this.highlight = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: selected
              ? Colors.white
              : highlight
              ? AppColors.warning
              : AppColors.ink,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: Colors.white,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}
