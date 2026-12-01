import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/screens/order_detail_screen.dart';
import 'package:sheetal_stores/widgets/invoice_actions.dart';
import 'package:sheetal_stores/widgets/order_progress.dart';

class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    required this.acting,
    this.onAccept,
    this.onReject,
    this.onPacked,
    this.showTimer = false,
    this.autoAccept = false,
  });

  final StoreOrder order;
  final bool acting;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onPacked;
  final bool showTimer;
  final bool autoAccept;

  @override
  Widget build(BuildContext context) {
    final left = order.secondsRemaining();
    final overdue = showTimer && left == 0;
    final urgent = showTimer && left <= 15;
    final timerColor = overdue || urgent
        ? AppColors.danger
        : left <= 30
            ? AppColors.warning
            : AppColors.online;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.id)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '#${order.orderNumber}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                            if (showTimer)
                              _TimerBadge(
                                label: overdue
                                    ? (autoAccept ? 'Auto-accepting…' : 'Moving to next store…')
                                    : clock(left),
                                color: timerColor,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatWhen(order.createdAt),
                          style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (!showTimer) _StatusPill(order: order),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                order.itemSummary,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                '${order.customerName} · ${order.address}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
              if (order.isAcceptedOpen) ...[
                const SizedBox(height: 14),
                OrderProgress(order: order),
              ],
              if (order.isStoreAccepted) ...[
                const SizedBox(height: 12),
                InvoiceActions(order: order, compact: true),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    rupees(order.total),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    order.paymentLabel,
                    style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ],
              ),
              if (onAccept != null || onReject != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: acting ? null : onReject,
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Reject'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: acting ? null : onAccept,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Accept'),
                        style: FilledButton.styleFrom(backgroundColor: AppColors.online),
                      ),
                    ),
                  ],
                ),
              ],
              if (onPacked != null && order.needsPacking) ...[
                const SizedBox(height: 14),
                MarkPackedButton(acting: acting, onPressed: onPacked!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class MarkPackedButton extends StatelessWidget {
  const MarkPackedButton({super.key, required this.acting, required this.onPressed});

  final bool acting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: acting ? null : onPressed,
        icon: const Icon(Icons.inventory_2_rounded),
        label: const Text('Packing completed · Mark Ready'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.purple,
          minimumSize: const Size.fromHeight(48),
        ),
      ),
    );
  }
}

class _TimerBadge extends StatelessWidget {
  const _TimerBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.order});

  final StoreOrder order;

  @override
  Widget build(BuildContext context) {
    final life = order.status.toLowerCase();
    final label = switch (life) {
      'out_for_delivery' => 'Out for delivery',
      'delivered' => 'Delivered',
      'cancelled' => 'Cancelled',
      _ when order.storeStatus.toLowerCase() == 'rejected' => 'Rejected',
      _ when order.needsPacking => 'Preparing',
      _ when order.isAcceptedOpen && order.hasPartner => 'Ready · partner coming',
      _ when order.isAcceptedOpen => 'Ready · finding partner',
      'placed' => 'New',
      _ => order.status,
    };
    final color = switch (life) {
      'delivered' => AppColors.online,
      'out_for_delivery' => AppColors.primary,
      _ => order.needsPacking ? AppColors.warning : AppColors.purple,
    };
    return Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: color));
  }
}
