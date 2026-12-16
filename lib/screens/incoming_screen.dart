import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/screens/active_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/order_card.dart';
import 'package:sheetal_stores/widgets/packing_empty_illustration.dart';

enum _OrderStage { preparing, ready, outForDelivery }

class IncomingScreen extends StatefulWidget {
  const IncomingScreen({super.key});

  @override
  State<IncomingScreen> createState() => _IncomingScreenState();
}

class _IncomingScreenState extends State<IncomingScreen> {
  _OrderStage _stage = _OrderStage.preparing;
  int _seenFocus = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final focus = StoreScope.of(context).focusIncoming;
    if (focus != _seenFocus) {
      _seenFocus = focus;
      _stage = _OrderStage.preparing;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final pending = session.pending;
    final preparing = session.preparing;
    final preparingAll = [...pending, ...preparing];
    final ready = session.readyForPickup;
    final out = session.outForDelivery;

    final rows = switch (_stage) {
      _OrderStage.preparing => preparingAll,
      _OrderStage.ready => ready,
      _OrderStage.outForDelivery => out,
    };

    final tabs = [
      (_OrderStage.preparing, 'Preparing', preparingAll.length),
      (_OrderStage.ready, 'Ready', ready.length),
      (_OrderStage.outForDelivery, 'Picked Up', out.length),
    ];

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _StagePill(
                  label: tabs[i].$2,
                  count: tabs[i].$3,
                  selected: _stage == tabs[i].$1,
                  onTap: () => setState(() => _stage = tabs[i].$1),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: session.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                if (_stage == _OrderStage.preparing && pending.isNotEmpty) ...[
                  if (session.autoAccept)
                    const _Note(
                      icon: Icons.timer_outlined,
                      text: 'Auto-accept is on. If nobody taps Accept, the order is accepted when the 60-second timer ends.',
                    )
                  else
                    const _Note(
                      icon: Icons.campaign_outlined,
                      text: 'Accept within 60 seconds. If Auto-accept is off and nobody accepts, the order is cancelled for the customer.',
                    ),
                  const SizedBox(height: 12),
                ],
                if (session.error != null) ...[
                  Text(session.error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                ],
                if (rows.isEmpty)
                  _emptyFor(_stage)
                else
                  for (final order in rows) ...[
                    Builder(
                      builder: (context) {
                        final isPending = !order.isStoreAccepted;
                        return OrderCard(
                          order: order,
                          acting: session.acting,
                          showTimer: isPending,
                          autoAccept: session.autoAccept,
                          approvedRiders: session.approvedRiders,
                          assignedRider: session.riderById(order.driverId),
                          onAssignRider: (!isPending &&
                                  (_stage == _OrderStage.preparing ||
                                      _stage == _OrderStage.ready))
                              ? (driverId) => _assignRider(context, order, driverId)
                              : null,
                          onAccept: isPending ? () => _accept(context, order) : null,
                          onReject: isPending ? () => _reject(context, order) : null,
                          onPacked: (!isPending && _stage == _OrderStage.preparing)
                              ? () => _markReady(context, order)
                              : null,
                          onVerifyPickupOtp: order.isPacked &&
                                  order.hasPartner &&
                                  !order.isPickedUp
                              ? (otp) => verifyPickupOtp(context, order, otp)
                              : null,
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyFor(_OrderStage stage) => switch (stage) {
        _OrderStage.preparing => const _Empty(
            title: 'No orders are currently being prepared!',
            body: 'New and accepted orders appear here until you mark packing completed.',
          ),
        _OrderStage.ready => const _Empty(
            title: 'No orders are ready for pickup!',
            body: 'Packed orders stay here until the delivery partner picks them up.',
          ),
        _OrderStage.outForDelivery => const _Empty(
            title: 'No orders are out for delivery!',
            body: 'Orders picked up by a delivery partner appear here until delivered.',
          ),
      };

  Future<void> _markReady(BuildContext context, StoreOrder order) async {
    final session = StoreScope.of(context);
    await markPacked(context, order);
    if (!mounted) return;
    if (session.pending.isEmpty && session.preparing.isEmpty) {
      setState(() => _stage = _OrderStage.ready);
    }
  }

  Future<void> _assignRider(
    BuildContext context,
    StoreOrder order,
    String driverId,
  ) async {
    final session = StoreScope.of(context);
    try {
      await session.assignOrderDriver(orderId: order.id, driverId: driverId);
      if (!context.mounted) return;
      final rider = session.riderById(driverId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            rider != null
                ? 'Assigned ${rider.fullName} to #${order.orderNumber}.'
                : 'Rider assigned to #${order.orderNumber}.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _accept(BuildContext context, StoreOrder order) async {
    final session = StoreScope.of(context);
    try {
      final message = await session.accept(order);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {}
  }

  Future<void> _reject(BuildContext context, StoreOrder order) async {
    final reason = await showRejectReason(context);
    if (reason == null || !context.mounted) return;
    try {
      final message = await StoreScope.of(context).reject(order, reason);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {}
  }
}

class _StagePill extends StatelessWidget {
  const _StagePill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF141118) : Colors.white,
      borderRadius: BorderRadius.circular(999),
      elevation: selected ? 0 : 0.5,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected ? null : Border.all(color: AppColors.line.withValues(alpha: 0.7)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : const Color(0xFF141118),
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.22)
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> showRejectReason(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Why is this order rejected?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Stock unavailable marks those items out of stock at this store. The order moves to the next store when one can fulfill it.',
                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, height: 1.35),
              ),
              const SizedBox(height: 12),
              for (final reason in const [
                'Stock unavailable',
                'Item not available',
                'Store is closed',
                'Cannot prepare this order',
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.block_rounded, color: AppColors.danger),
                  title: Text(reason, style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => Navigator.pop(context, reason),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 36),
      child: Column(
        children: [
          const PackingEmptyIllustration(size: 196),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF4B4758),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, height: 1.4),
          ),
        ],
      ),
    );
  }
}
