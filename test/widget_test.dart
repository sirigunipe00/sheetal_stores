import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/widgets/order_card.dart';

void main() {
  testWidgets('incoming order shows the countdown and accept action', (tester) async {
    final order = StoreOrder(
      id: 'order-1',
      orderNumber: 'SHT947977',
      status: 'placed',
      storeStatus: 'pending',
      paymentMethod: 'cod',
      paymentStatus: 'pending',
      total: 180,
      customerName: 'Meera',
      customerPhone: '9000000000',
      address: 'Jubilee Hills',
      createdAt: DateTime.now(),
      assignedAt: DateTime.now(),
      items: const [
        StoreOrderItem(
          name: 'Authentic Kulfi',
          unitLabel: '100 ml',
          unitPrice: 50,
          quantity: 2,
          lineTotal: 100,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderCard(
            order: order,
            acting: false,
            showTimer: true,
            onAccept: () {},
            onReject: () {},
          ),
        ),
      ),
    );

    expect(find.text('#SHT947977'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Print'), findsNothing);
    expect(find.text('Download'), findsNothing);
    expect(find.textContaining('Kulfi'), findsOneWidget);
  });

  testWidgets('accepted order shows invoice print and download', (tester) async {
    final order = StoreOrder.fromMap({
      'id': 'order-2',
      'order_number': 'SHT947978',
      'status': 'placed',
      'store_status': 'accepted',
      'total': 180,
      'items': [],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OrderCard(order: order, acting: false)),
      ),
    );

    expect(find.text('Print'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
  });
}
