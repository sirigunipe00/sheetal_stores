import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/screens/active_screen.dart';
import 'package:sheetal_stores/screens/incoming_screen.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/invoice_actions.dart';
import 'package:sheetal_stores/widgets/order_card.dart';
import 'package:sheetal_stores/widgets/order_progress.dart';
import 'package:url_launcher/url_launcher.dart';

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final order = session.findOrder(orderId);
    if (order == null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Order')),
        body: const Center(child: Text('This order is no longer on this store.')),
      );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text('#${order.orderNumber}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (order.isAcceptedOpen) ...[
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OrderProgress(order: order),
                    const SizedBox(height: 12),
                    Text(
                      order.needsPacking
                          ? 'Pack all items, then tap Packing completed. The partner can pick up only after this.'
                          : order.isPickedUp
                              ? 'The delivery partner has picked up this order.'
                              : order.hasPartner
                                  ? 'Packed. The delivery partner is on the way to pick it up.'
                                  : 'Packed. Waiting for a delivery partner to accept.',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: order.needsPacking ? AppColors.warning : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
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
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order.customerName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(order.address, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35)),
                  if (order.customerPhone.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => launchUrl(Uri.parse('tel:${order.customerPhone}')),
                      icon: const Icon(Icons.call_rounded),
                      label: Text(order.customerPhone),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (final item in order.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Text(
                            '${item.quantity}×',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.unitLabel.isEmpty ? item.name : '${item.name} (${item.unitLabel})',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(rupees(item.lineTotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(order.paymentLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(rupees(order.total), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (order.isStoreAccepted) ...[
            const SizedBox(height: 16),
            InvoiceActions(order: order),
          ],
          if (order.needsPacking) ...[
            const SizedBox(height: 16),
            MarkPackedButton(
              acting: session.acting,
              onPressed: () => markPacked(context, order),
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
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
    );
  }
}
