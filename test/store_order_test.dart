import 'package:flutter_test/flutter_test.dart';
import 'package:sheetal_stores/core/format.dart';
import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/models/store_history.dart';
import 'package:sheetal_stores/models/store_order.dart';
import 'package:sheetal_stores/services/invoice_service.dart';

void main() {
  test('response window is 60 seconds from assignment', () {
    final assigned = DateTime(2026, 11, 30, 13, 0, 0);
    final order = StoreOrder(
      id: '1',
      orderNumber: 'SHT100',
      status: 'placed',
      storeStatus: 'pending',
      paymentMethod: 'cod',
      paymentStatus: 'pending',
      total: 120,
      customerName: 'Asha',
      customerPhone: '9876543210',
      address: 'Banjara Hills',
      createdAt: assigned,
      assignedAt: assigned,
      items: const [],
    );

    expect(order.needsResponse, isTrue);
    expect(order.secondsRemaining(assigned.add(const Duration(seconds: 15))), 45);
    expect(order.secondsRemaining(assigned.add(const Duration(seconds: 60))), 0);
    expect(order.secondsRemaining(assigned.add(const Duration(seconds: 90))), 0);
  });

  test('parses a store order from the orders table', () {
    final order = StoreOrder.fromMap({
      'id': '4d7e7f6e-0238-4383-b51f-1e0896fb11ee',
      'order_number': 'SHT947977',
      'status': 'placed',
      'store_status': 'pending',
      'payment_method': 'cod',
      'payment_status': 'pending',
      'total': 180,
      'customer_name': 'Meera',
      'customer_phone': '9000000000',
      'delivery_address': 'Jubilee Hills',
      'created_at': '2026-11-30T13:00:00',
      'store_assigned_at': '2026-11-30T07:30:00+00:00',
      'items': [
        {
          'product_id': 10,
          'product_name': 'Authentic Kulfi (100 ml)',
          'unit_label': '100 ml',
          'unit_price': 50,
          'quantity': 2,
          'line_total': 100,
        },
      ],
    });

    expect(order.orderNumber, 'SHT947977');
    expect(order.address, 'Jubilee Hills');
    expect(order.items.single.productId, 10);
    expect(order.items.single.quantity, 2);
    expect(order.needsResponse, isTrue);
    expect(order.paymentLabel, 'Cash on delivery');
    expect(order.invoiceLabel, 'INV-SHT947977');
  });

  test('invoice pdf includes the order for store records', () async {
    final order = StoreOrder.fromMap({
      'id': 'abc',
      'order_number': 'SHT100',
      'status': 'placed',
      'store_status': 'pending',
      'invoice_number': 'INV-2026-001001',
      'subtotal': 100,
      'delivery_fee': 20,
      'handling_fee': 10,
      'total': 130,
      'customer_name': 'Meera',
      'delivery_address': 'Jubilee Hills',
      'items': [
        {
          'product_name': 'Authentic Kulfi',
          'unit_label': '100 ml',
          'unit_price': 50,
          'quantity': 2,
          'line_total': 100,
        },
      ],
    });

    final bytes = await StoreInvoice.buildPdf(order, null);
    expect(order.invoiceLabel, 'INV-2026-001001');
    expect(bytes.length, greaterThan(500));
  });

  test('handshake failures show as a connection error', () {
    expect(
      explainError(
        Exception('HandshakeException: Connection terminated during handshake'),
      ),
      'Connection error',
    );
    expect(
      explainError('ClientException: Connection closed before full header was received'),
      'Connection error',
    );
  });

  test('delivered orders this store accepted are history, not incoming', () {
    final order = StoreOrder.fromMap({
      'id': 'abc',
      'status': 'delivered',
      'store_status': 'accepted',
      'total': 50,
      'items': [],
    });
    expect(order.needsResponse, isFalse);
    expect(order.isHistory, isTrue);
  });

  test('history ranges cover whole local days', () {
    final now = DateTime(2026, 12, 1, 9, 30);
    final today = HistoryRange.today.bounds(now);
    expect(today.from, DateTime(2026, 12, 1));
    expect(today.to, DateTime(2026, 12, 2));

    final yesterday = HistoryRange.yesterday.bounds(now);
    expect(yesterday.from, DateTime(2026, 11, 30));
    expect(yesterday.to, DateTime(2026, 12, 1));

    final all = HistoryRange.all.bounds(now);
    expect(all.from, isNull);
    expect(all.to, isNull);
  });

  test('orders the store never handled stay out of history', () {
    final paymentFailed = StoreOrder.fromMap({
      'id': 'x1',
      'status': 'cancelled',
      'store_status': 'pending',
      'total': 50,
      'items': [],
    });
    expect(paymentFailed.isHistory, isFalse);

    final rejected = StoreOrder.fromMap({
      'id': 'x2',
      'status': 'cancelled',
      'store_status': 'rejected',
      'total': 50,
      'items': [],
    });
    expect(rejected.isHistory, isTrue);
  });

  test('accepted orders need packing until the store marks them packed', () {
    final accepted = StoreOrder.fromMap({
      'id': 'p1',
      'status': 'preparing',
      'store_status': 'accepted',
      'driver_id': 'partner-1',
      'total': 50,
      'items': [],
    });
    expect(accepted.needsPacking, isTrue);

    final packed = StoreOrder.fromMap({
      'id': 'p1',
      'status': 'preparing',
      'store_status': 'accepted',
      'driver_id': 'partner-1',
      'store_packed_at': '2026-11-30T11:20:00+00:00',
      'total': 50,
      'items': [],
    });
    expect(packed.isPacked, isTrue);
    expect(packed.needsPacking, isFalse);
    expect(packed.isPickedUp, isFalse);

    final pickedUp = StoreOrder.fromMap({
      'id': 'p1',
      'status': 'out_for_delivery',
      'store_status': 'accepted',
      'store_packed_at': '2026-11-30T11:20:00+00:00',
      'total': 50,
      'items': [],
    });
    expect(pickedUp.isPickedUp, isTrue);
    expect(pickedUp.needsPacking, isFalse);
  });

  test('inventory item is in stock only when available with positive qty', () {
    final zero = InventoryItem.fromMap({
      'product_id': 1,
      'name': 'Kulfi',
      'stock_qty': 0,
      'is_available': true,
    });
    expect(zero.inStock, isFalse);

    final paused = InventoryItem.fromMap({
      'product_id': 2,
      'name': 'Kulfi',
      'stock_qty': 10,
      'is_available': false,
    });
    expect(paused.inStock, isFalse);

    final ready = paused.copyWith(isAvailable: true);
    expect(ready.inStock, isTrue);
    expect(InventoryFilter.inStock.rpcKey, 'in_stock');
    expect(InventoryFilter.outOfStock.rpcKey, 'out_of_stock');
  });
}
