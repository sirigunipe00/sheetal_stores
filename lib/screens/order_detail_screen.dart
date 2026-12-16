import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
import 'package:sheetal_stores/screens/active_screen.dart';
import 'package:sheetal_stores/screens/incoming_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/invoice_actions.dart';
import 'package:sheetal_stores/widgets/order_card.dart';
import 'package:url_launcher/url_launcher.dart';

const _teal = Color(0xFF0F8F7E);
const _blue = Color(0xFF2563EB);

/// Full order view for store staff: status, timeline, items, bill, rider, customer.
class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId, this.fallback});

  final String orderId;

  /// Used when the order is not in the live lists (reports, rider history).
  final StoreOrder? fallback;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  OrderExtras? _extras;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadExtras());
  }

  Future<void> _loadExtras() async {
    try {
      final extras = await StoreScope.of(context).fetchOrderExtras(widget.orderId);
      if (!mounted) return;
      setState(() => _extras = extras);
    } catch (_) {
      // Details still render from the order itself; extras are a bonus.
    }
  }

  Future<void> _refresh() async {
    await StoreScope.of(context).refresh();
    await _loadExtras();
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final order = session.findOrder(widget.orderId) ?? widget.fallback;
    if (order == null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Order Details')),
        body: const Center(child: Text('This order is no longer on this store.')),
      );
    }

    final storeRider = session.riderById(order.driverId);
    final riderName = _extras?.driverName ?? storeRider?.fullName ?? order.driverName;
    final riderPhone = _extras?.driverPhone ?? storeRider?.phone ?? order.driverPhone;
    final riderVehicle =
        _extras?.driverVehicleNumber ?? storeRider?.vehicleNumber ?? order.driverVehicleNumber;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Order Details')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (order.needsResponse)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  order.secondsRemaining() == 0
                      ? 'Response window has ended. Accept or reject now.'
                      : 'Respond within ${clock(order.secondsRemaining())}',
                  style: TextStyle(
                    color: order.secondsRemaining() <= 15 ? AppColors.danger : AppColors.warning,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HeaderSection(order: order, extras: _extras),
                  const Divider(height: 1),
                  _TimelineSection(order: order),
                  const Divider(height: 1),
                  _ItemsSection(
                    order: order,
                    riderName: riderName,
                    riderPhone: riderPhone,
                    riderVehicle: riderVehicle,
                  ),
                  const Divider(height: 1),
                  _CustomerSection(order: order, extras: _extras),
                ],
              ),
            ),
            if (order.needsPacking) ...[
              const SizedBox(height: 16),
              MarkPackedButton(
                acting: session.acting,
                onPressed: () => markPacked(context, order),
              ),
            ],
            if (order.isPacked && order.hasPartner && !order.isPickedUp) ...[
              const SizedBox(height: 16),
              PickupOtpVerification(
                acting: session.acting,
                onVerify: (otp) => verifyPickupOtp(context, order, otp),
              ),
            ],
            if (order.needsResponse) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: session.acting
                    ? null
                    : () async {
                        try {
                          final message = await session.accept(order);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(message)));
                          Navigator.pop(context);
                        } catch (_) {}
                      },
                style: FilledButton.styleFrom(backgroundColor: AppColors.online),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Accept order'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: session.acting
                    ? null
                    : () async {
                        final reason = await showRejectReason(context);
                        if (reason == null || !context.mounted) return;
                        try {
                          final message = await session.reject(order, reason);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(message)));
                          Navigator.pop(context);
                        } catch (_) {}
                      },
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                icon: const Icon(Icons.close_rounded),
                label: const Text('Reject order'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header: id, placed time, status badge, customer order count
// ---------------------------------------------------------------------------

class _HeaderSection extends StatelessWidget {
  const _HeaderSection({required this.order, required this.extras});

  final StoreOrder order;
  final OrderExtras? extras;

  @override
  Widget build(BuildContext context) {
    final (label, color) = _statusOf(order);
    final firstName = order.customerName.trim().split(' ').first;
    final count = extras?.customerOrdersCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'ID: ${order.orderNumber}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _dateTime(order.createdAt),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const Spacer(),
              if (count != null)
                Text(
                  '$count order${count == 1 ? '' : 's'} by $firstName',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
          if (order.storeStatus.toLowerCase() == 'rejected' &&
              (order.rejectReason ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Rejected: ${order.rejectReason}',
              style: const TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static (String, Color) _statusOf(StoreOrder o) {
    final life = o.status.toLowerCase();
    if (o.storeStatus.toLowerCase() == 'rejected') return ('REJECTED', AppColors.danger);
    if (life == 'cancelled') return ('CANCELLED', AppColors.danger);
    if (life == 'delivered') return ('DELIVERED', _teal);
    if (life == 'out_for_delivery') return ('PICKED UP', _blue);
    if (o.isStoreAccepted && o.isPacked) return ('READY', _blue);
    if (o.isStoreAccepted) return ('PREPARING', AppColors.warning);
    return ('NEW ORDER', AppColors.primary);
  }
}

// ---------------------------------------------------------------------------
// Timeline: Placed -> Accepted -> Partner assigned -> Ready -> Picked up -> Delivered
// ---------------------------------------------------------------------------

class _TimelineSection extends StatelessWidget {
  const _TimelineSection({required this.order});

  final StoreOrder order;

  @override
  Widget build(BuildContext context) {
    final delivered = order.isDelivered;
    final pickedUp = order.isPickedUp;
    final accepted = order.isStoreAccepted;
    final steps = <({String label, bool done, DateTime? at})>[
      (label: 'Placed', done: true, at: order.createdAt),
      (
        label: 'Accepted',
        done: accepted,
        at: accepted ? (order.storeRespondedAt ?? order.assignedAt) : null,
      ),
      (
        label: 'Delivery partner\nassigned',
        done: order.hasPartner,
        at: order.hasPartner ? order.driverAssignedAt : null,
      ),
      (label: 'Ready', done: order.isPacked || pickedUp, at: order.packedAt),
      (label: 'Picked up', done: pickedUp, at: pickedUp ? order.pickedUpAt : null),
      (
        label: 'Delivered',
        done: delivered,
        at: delivered ? (order.deliveredAt ?? order.updatedAt) : null,
      ),
    ];

    final minutes = delivered && (order.deliveredAt ?? order.updatedAt) != null
        ? (order.deliveredAt ?? order.updatedAt)!.difference(order.createdAt).inMinutes
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ORDER TIMELINE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                    color: AppColors.muted,
                  ),
                ),
                if (minutes != null && minutes >= 0)
                  Text(
                    'Delivered in $minutes minutes',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < steps.length; i++)
                Expanded(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 2.5,
                              color: i == 0
                                  ? Colors.transparent
                                  : (steps[i].done ? AppColors.online : AppColors.line),
                            ),
                          ),
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: steps[i].done ? AppColors.online : const Color(0xFFECE9F2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              steps[i].done ? Icons.check_rounded : Icons.circle,
                              size: steps[i].done ? 15 : 7,
                              color: steps[i].done ? Colors.white : AppColors.muted,
                            ),
                          ),
                          Expanded(
                            child: Container(
                              height: 2.5,
                              color: i == steps.length - 1
                                  ? Colors.transparent
                                  : (steps[i + 1].done ? AppColors.online : AppColors.line),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        steps[i].label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.2,
                          fontWeight: steps[i].done ? FontWeight.w700 : FontWeight.w600,
                          color: steps[i].done ? AppColors.ink : AppColors.muted,
                        ),
                      ),
                      if (steps[i].done && steps[i].at != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          _clockTime(steps[i].at!),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Items, bill, rider banner
// ---------------------------------------------------------------------------

class _ItemsSection extends StatelessWidget {
  const _ItemsSection({
    required this.order,
    required this.riderName,
    required this.riderPhone,
    required this.riderVehicle,
  });

  final StoreOrder order;
  final String? riderName;
  final String? riderPhone;
  final String? riderVehicle;

  @override
  Widget build(BuildContext context) {
    final itemsTotal = order.items.fold<int>(0, (sum, i) => sum + i.lineTotal);
    final subtotal = order.subtotal > 0 ? order.subtotal : itemsTotal;
    final paid = order.paymentStatus.toLowerCase() == 'paid';
    final isCod = order.paymentMethod.toLowerCase() == 'cod';
    final badgeText = paid ? 'PAID' : (isCod ? 'COD' : 'PENDING');
    final badgeColor = paid ? _teal : AppColors.warning;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'ORDER DETAILS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: AppColors.muted,
                ),
              ),
              if (order.invoiceNumber != null && order.invoiceNumber!.trim().isNotEmpty)
                Text(
                  order.invoiceNumber!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (order.items.isEmpty)
            const Text(
              'No item details recorded for this order.',
              style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
            )
          else
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.quantity} x ${item.name}',
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                          ),
                          if (item.unitLabel.isNotEmpty)
                            Text(
                              'Size: ${item.unitLabel}',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      rupees(item.lineTotal),
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
          const Divider(height: 20),
          _BillRow(label: '${order.pieceCount} items', value: rupees(subtotal)),
          if (order.deliveryFee > 0)
            _BillRow(label: 'Delivery fee', value: rupees(order.deliveryFee)),
          if (order.handlingFee > 0)
            _BillRow(label: 'Handling fee', value: rupees(order.handlingFee)),
          const Divider(height: 20),
          Row(
            children: [
              const Text(
                'Total Bill',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: badgeColor, width: 1.4),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: badgeColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                rupees(order.total),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _RiderBanner(
            order: order,
            name: riderName,
            phone: riderPhone,
            vehicle: riderVehicle,
          ),
          if (order.isStoreAccepted) ...[
            const SizedBox(height: 14),
            InvoiceActions(order: order),
          ],
        ],
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _RiderBanner extends StatelessWidget {
  const _RiderBanner({
    required this.order,
    required this.name,
    required this.phone,
    required this.vehicle,
  });

  final StoreOrder order;
  final String? name;
  final String? phone;
  final String? vehicle;

  @override
  Widget build(BuildContext context) {
    final life = order.status.toLowerCase();
    if (order.storeStatus.toLowerCase() == 'rejected' || life == 'cancelled') {
      return const SizedBox.shrink();
    }

    final who = (name == null || name!.isEmpty) ? 'Delivery partner' : name!;
    final String message;
    if (order.isDelivered) {
      final at = order.deliveredAt ?? order.updatedAt;
      message = at != null
          ? '$who delivered the order at ${_clockTime(at)}'
          : '$who delivered the order';
    } else if (order.isPickedUp) {
      message = order.pickedUpAt != null
          ? '$who picked up the order at ${_clockTime(order.pickedUpAt!)}'
          : '$who picked up the order';
    } else if (order.hasPartner) {
      final v = (vehicle == null || vehicle!.isEmpty) ? '' : ' ($vehicle)';
      message = '$who$v is assigned to this order';
    } else if (order.isStoreAccepted) {
      message = 'Waiting for a delivery partner to accept';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F6FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE6E3EE)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Color(0xFFE9E6F0),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.two_wheeler_rounded, color: AppColors.purple, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.3),
            ),
          ),
          if (order.hasPartner && phone != null && phone!.isNotEmpty)
            IconButton(
              onPressed: () => launchUrl(Uri.parse('tel:$phone')),
              icon: const Icon(Icons.call_rounded, color: AppColors.online),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Customer details
// ---------------------------------------------------------------------------

class _CustomerSection extends StatelessWidget {
  const _CustomerSection({required this.order, required this.extras});

  final StoreOrder order;
  final OrderExtras? extras;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CUSTOMER DETAILS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          _InfoLine(label: 'Name', value: order.customerName),
          if (extras != null)
            _InfoLine(
              label: 'Orders placed till date',
              value: '${extras!.customerOrdersCount}',
            ),
          if (order.customerPhone.isNotEmpty)
            InkWell(
              onTap: () => launchUrl(Uri.parse('tel:${order.customerPhone}')),
              child: _InfoLine(label: 'Phone', value: order.customerPhone, link: true),
            ),
          if (order.address.isNotEmpty) _InfoLine(label: 'Locality', value: order.address),
          _InfoLine(label: 'Payment', value: order.paymentLabel),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value, this.link = false});

  final String label;
  final String value;
  final bool link;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(fontSize: 15, height: 1.35, color: Color(0xFF4B4758)),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: link ? _blue : const Color(0xFF4B4758),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Formatting helpers
// ---------------------------------------------------------------------------

String _clockTime(DateTime t) {
  final local = t.toLocal();
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m ${local.hour >= 12 ? 'PM' : 'AM'}';
}

String _dateTime(DateTime t) {
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  final local = t.toLocal();
  return '${_clockTime(local)} | ${local.day} ${months[local.month - 1]}';
}
