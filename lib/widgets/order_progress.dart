import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/models/store_order.dart';

/// Accepted → Packed (store) → Picked up (partner) → Delivered.
class OrderProgress extends StatelessWidget {
  const OrderProgress({super.key, required this.order});

  final StoreOrder order;

  @override
  Widget build(BuildContext context) {
    final steps = [
      ('Preparing', true),
      ('Ready', order.isPacked || order.isPickedUp),
      ('Out for delivery', order.isPickedUp),
      ('Delivered', order.status.toLowerCase() == 'delivered'),
    ];
    final current = steps.indexWhere((step) => !step.$2);
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 18),
                color: steps[i].$2 ? AppColors.online : AppColors.line,
              ),
            ),
          _Step(
            label: steps[i].$1,
            done: steps[i].$2,
            current: i == current,
          ),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.done, required this.current});

  final String label;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final color = done
        ? AppColors.online
        : current
            ? AppColors.warning
            : AppColors.muted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.online : Colors.white,
            border: Border.all(color: color, width: 2),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
              : current
                  ? Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                      ),
                    )
                  : null,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: done || current ? FontWeight.w800 : FontWeight.w600,
            color: done || current ? AppColors.plum : AppColors.muted,
          ),
        ),
      ],
    );
  }
}
