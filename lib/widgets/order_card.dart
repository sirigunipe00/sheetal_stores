import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/models/store_suite_models.dart';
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
    this.approvedRiders = const [],
    this.assignedRider,
    this.onAssignRider,
    this.onVerifyPickupOtp,
    this.showTimer = false,
    this.autoAccept = false,
  });

  final StoreOrder order;
  final bool acting;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onPacked;
  final Future<void> Function(String otp)? onVerifyPickupOtp;
  final List<StoreRider> approvedRiders;
  final StoreRider? assignedRider;
  final ValueChanged<String>? onAssignRider;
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
                                    ? (autoAccept ? 'Auto-accepting…' : 'Auto-cancelling…')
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
              if (order.isPacked && order.packedAt != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 15, color: AppColors.online),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Accepted & Packed at ${_shortTime(order.packedAt!)} • Inventory Stock Deducted',
                        style: const TextStyle(
                          color: AppColors.online,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (order.isAcceptedOpen && !order.isPickedUp && onAssignRider != null) ...[
                const SizedBox(height: 12),
                _RiderDropdown(
                  approvedRiders: approvedRiders,
                  selectedRiderId: order.driverId,
                  assignedRider: assignedRider,
                  acting: acting,
                  onChanged: onAssignRider!,
                ),
              ] else if (order.hasPartner && assignedRider != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F5FA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.two_wheeler_rounded, size: 17, color: AppColors.purple),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Rider: ${assignedRider!.dropdownLabel}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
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
              if (order.isPacked && order.hasPartner && !order.isPickedUp && onVerifyPickupOtp != null) ...[
                const SizedBox(height: 14),
                PickupOtpVerification(
                  acting: acting,
                  onVerify: onVerifyPickupOtp!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 4-digit partner pickup OTP entry — shared by order list cards and detail screen.
class PickupOtpVerification extends StatefulWidget {
  const PickupOtpVerification({
    super.key,
    required this.acting,
    required this.onVerify,
  });

  final bool acting;
  final Future<void> Function(String otp) onVerify;

  @override
  State<PickupOtpVerification> createState() => _PickupOtpVerificationState();
}

class _PickupOtpVerificationState extends State<PickupOtpVerification> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final otp = _controller.text.trim();
    if (otp.length != 4) return;
    await widget.onVerify(otp);
    if (!mounted) return;
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.text.trim().length == 4;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7FB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderPink),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.pin_rounded, size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Enter partner pickup code',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Ask the delivery partner for the 4-digit code shown in their app.',
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _controller,
                  enabled: !widget.acting,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6,
                    color: AppColors.ink,
                  ),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '••••',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.borderPink),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: widget.acting || !ready ? null : (_) => _submit(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: widget.acting || !ready ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: widget.acting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Text('Verify', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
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
        icon: const Icon(Icons.check_circle_outline_rounded),
        label: const Text('Mark Ready (Deducts Stock)'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.online,
          minimumSize: const Size.fromHeight(48),
        ),
      ),
    );
  }
}

class _RiderDropdown extends StatelessWidget {
  const _RiderDropdown({
    required this.approvedRiders,
    required this.selectedRiderId,
    required this.assignedRider,
    required this.acting,
    required this.onChanged,
  });

  final List<StoreRider> approvedRiders;
  final String? selectedRiderId;
  final StoreRider? assignedRider;
  final bool acting;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final assigned = assignedRider != null ||
        (selectedRiderId != null && selectedRiderId!.isNotEmpty);

    // Once a rider is assigned, freeze the control (read-only).
    if (assigned) {
      String label = 'Assigned';
      if (assignedRider != null) {
        label = assignedRider!.dropdownLabel;
      } else if (selectedRiderId != null) {
        for (final r in approvedRiders) {
          if (r.id == selectedRiderId) {
            label = r.dropdownLabel;
            break;
          }
        }
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2563EB), width: 1.4),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_outline_rounded, size: 17, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Rider: $label',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: AppColors.ink,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Text(
              'Assigned',
              style: TextStyle(
                color: Color(0xFF2563EB),
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      );
    }

    // Only online partners can be assigned by the store.
    final onlineRiders = approvedRiders.where((r) => r.isOnline).toList();

    if (onlineRiders.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F5FA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: const Row(
          children: [
            Icon(Icons.two_wheeler_rounded, size: 17, color: AppColors.muted),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'No online riders right now. Ask a partner to go online, then assign.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return InputDecorator(
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        filled: true,
        fillColor: const Color(0xFFF9F8FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.line),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: null,
          isExpanded: true,
          isDense: true,
          hint: const Text(
            'Assign online rider...',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: AppColors.ink,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          items: [
            for (final rider in onlineRiders)
              DropdownMenuItem<String>(
                value: rider.id,
                child: Text(
                  'Rider: ${rider.dropdownLabel} • Online',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: acting
              ? null
              : (id) {
                  if (id != null) onChanged(id);
                },
        ),
      ),
    );
  }
}

String _shortTime(DateTime t) {
  final h = t.hour == 0 ? 12 : (t.hour > 12 ? t.hour - 12 : t.hour);
  final m = t.minute.toString().padLeft(2, '0');
  final suffix = t.hour >= 12 ? 'PM' : 'AM';
  return '$h:$m $suffix';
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
