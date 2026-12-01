import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/state/store_scope.dart';
import 'package:sheetal_stores/widgets/order_card.dart';

Future<void> markPacked(BuildContext context, StoreOrder order) async {
  final messenger = ScaffoldMessenger.of(context);
  final session = StoreScope.of(context);
  try {
    final message = await session.markPacked(order);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(content: Text(session.error ?? 'Could not mark the order packed.')),
    );
  }
}

class ActiveScreen extends StatelessWidget {
  const ActiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = StoreScope.of(context);
    final rows = session.active;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: session.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 64),
              child: Column(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 56, color: AppColors.borderPink),
                  SizedBox(height: 12),
                  Text('No orders in progress', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  SizedBox(height: 6),
                  Text(
                    'Accepted orders stay here. Mark each one packed so the partner can pick it up.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            )
          else
            for (final order in rows) ...[
              OrderCard(
                order: order,
                acting: session.acting,
                onPacked: () => markPacked(context, order),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}
