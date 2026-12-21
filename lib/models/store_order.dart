import 'dart:convert';

class StoreOrderItem {
  const StoreOrderItem({
    required this.name,
    required this.unitLabel,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    this.productId,
  });

  final String name;
  final String unitLabel;
  final int unitPrice;
  final int quantity;
  final int lineTotal;
  final int? productId;

  factory StoreOrderItem.fromMap(Map<String, dynamic> map) {
    return StoreOrderItem(
      name: map['product_name']?.toString() ?? 'Ice cream',
      unitLabel: map['unit_label']?.toString() ?? '',
      unitPrice: _asInt(map['unit_price']),
      quantity: _asInt(map['quantity']) == 0 ? 1 : _asInt(map['quantity']),
      lineTotal: _asInt(map['line_total']),
      productId: _asInt(map['product_id']) == 0 ? null : _asInt(map['product_id']),
    );
  }
}

class StoreOrder {
  const StoreOrder({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.storeStatus,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.total,
    required this.customerName,
    required this.customerPhone,
    required this.address,
    required this.createdAt,
    required this.assignedAt,
    required this.items,
    this.subtotal = 0,
    this.deliveryFee = 0,
    this.handlingFee = 0,
    this.invoiceNumber,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.driverVehicleNumber,
    this.rejectReason,
    this.packedAt,
    this.storeRespondedAt,
    this.updatedAt,
    this.driverAssignedAt,
    this.pickedUpAt,
    this.deliveredAt,
  });

  /// Store staff must accept or reject inside this window.
  static const responseWindow = Duration(seconds: 60);

  final String id;
  final String orderNumber;
  final String status;
  final String storeStatus;
  final String paymentMethod;
  final String paymentStatus;
  final int total;
  final int subtotal;
  final int deliveryFee;
  final int handlingFee;
  final String? invoiceNumber;
  final String customerName;
  final String customerPhone;
  final String address;
  final DateTime createdAt;
  final DateTime assignedAt;
  final List<StoreOrderItem> items;
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? driverVehicleNumber;
  final String? rejectReason;
  final DateTime? packedAt;
  final DateTime? storeRespondedAt;
  final DateTime? updatedAt;
  final DateTime? driverAssignedAt;
  final DateTime? pickedUpAt;
  final DateTime? deliveredAt;

  bool get isDelivered => status.toLowerCase() == 'delivered';

  bool get isPacked => packedAt != null;

  bool get isStoreAccepted => storeStatus.toLowerCase() == 'accepted';

  bool get hasPartner => driverId != null && driverId!.isNotEmpty;

  bool get isPickedUp {
    final life = status.toLowerCase();
    return life == 'out_for_delivery' || life == 'delivered';
  }

  /// Accepted by the store and still waiting to be packed.
  bool get needsPacking => isAcceptedOpen && !isPacked && !isPickedUp;

  bool get needsResponse {
    final store = storeStatus.toLowerCase();
    final life = status.toLowerCase();
    return store == 'pending' &&
        (life == 'placed' || life == 'preparing') &&
        (driverId == null || driverId!.isEmpty);
  }

  bool get isAcceptedOpen {
    final life = status.toLowerCase();
    return storeStatus.toLowerCase() == 'accepted' &&
        (life == 'placed' || life == 'preparing' || life == 'out_for_delivery');
  }

  /// Finished orders this store actually handled (accepted or rejected).
  bool get isHistory {
    final life = status.toLowerCase();
    if (storeStatus.toLowerCase() == 'rejected') return true;
    return isStoreAccepted && (life == 'delivered' || life == 'cancelled');
  }

  int secondsRemaining([DateTime? now]) {
    final clock = now ?? DateTime.now();
    final left = responseWindow.inSeconds - clock.difference(assignedAt).inSeconds;
    return left < 0 ? 0 : left;
  }

  bool get isOverdue => needsResponse && secondsRemaining() == 0;

  String get invoiceLabel {
    final number = invoiceNumber?.trim();
    if (number != null && number.isNotEmpty) return number;
    return 'INV-$orderNumber';
  }

  String get paymentLabel {
    if (paymentMethod.toLowerCase() == 'cod') return 'Cash on delivery';
    if (paymentStatus.toLowerCase() == 'paid') return 'Paid online';
    return 'Online payment';
  }

  String get itemSummary {
    if (items.isEmpty) return 'Ice cream order';
    final first = '${items.first.quantity} × ${items.first.name}';
    if (items.length == 1) return first;
    return '$first + ${items.length - 1} more';
  }

  int get pieceCount => items.fold<int>(0, (sum, item) => sum + item.quantity);

  StoreOrder withStoreStatus(String nextStatus) {
    return StoreOrder(
      id: id,
      orderNumber: orderNumber,
      status: status,
      storeStatus: nextStatus,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      total: total,
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      handlingFee: handlingFee,
      invoiceNumber: invoiceNumber,
      customerName: customerName,
      customerPhone: customerPhone,
      address: address,
      createdAt: createdAt,
      assignedAt: assignedAt,
      items: items,
      driverId: driverId,
      driverName: driverName,
      driverPhone: driverPhone,
      driverVehicleNumber: driverVehicleNumber,
      rejectReason: rejectReason,
      packedAt: packedAt,
      storeRespondedAt: storeRespondedAt,
      updatedAt: updatedAt,
      driverAssignedAt: driverAssignedAt,
      pickedUpAt: pickedUpAt,
      deliveredAt: deliveredAt,
    );
  }

  factory StoreOrder.fromMap(Map<String, dynamic> map) {
    final created = _parseTime(map['created_at']) ?? DateTime.now();
    final assigned = _parseTime(map['store_assigned_at']) ?? created;
    final id = map['id']?.toString() ?? '';
    final number = map['order_number']?.toString() ??
        (id.length > 6 ? 'SHT${id.substring(0, 6).toUpperCase()}' : 'SHT');
    final driver = map['driver_id']?.toString();
    return StoreOrder(
      id: id,
      orderNumber: number,
      status: map['status']?.toString() ?? 'placed',
      storeStatus: map['store_status']?.toString() ?? 'pending',
      paymentMethod: map['payment_method']?.toString() ?? 'cod',
      paymentStatus: map['payment_status']?.toString() ?? 'pending',
      total: _asInt(map['total'] ?? map['grand_total']),
      subtotal: _asInt(map['subtotal']),
      deliveryFee: _asInt(map['delivery_fee']),
      handlingFee: _asInt(map['handling_fee']),
      invoiceNumber: map['invoice_number']?.toString(),
      customerName: map['customer_name']?.toString().trim().isNotEmpty == true
          ? map['customer_name'].toString()
          : 'Customer',
      customerPhone: map['customer_phone']?.toString() ?? '',
      address: _addressOf(map),
      createdAt: created,
      assignedAt: assigned,
      items: _itemsOf(map),
      driverId: (driver == null || driver.isEmpty || driver == 'null')
          ? null
          : driver,
      driverName: _driverField(map, 'full_name', 'driver_name'),
      driverPhone: _driverField(map, 'phone', 'driver_phone'),
      driverVehicleNumber: _driverField(map, 'vehicle_number', 'driver_vehicle_number'),
      rejectReason: map['store_reject_reason']?.toString(),
      packedAt: _parseTime(map['store_packed_at']),
      storeRespondedAt: _parseTime(map['store_responded_at']),
      updatedAt: _parseTime(map['updated_at']),
      driverAssignedAt: _parseTime(map['driver_assigned_at']),
      pickedUpAt: _parseTime(map['picked_up_at']),
      deliveredAt: _parseTime(map['delivered_at']),
    );
  }
}

String? _driverField(
  Map<String, dynamic> map,
  String nestedKey,
  String flatKey,
) {
  final nested = map['drivers'];
  if (nested is Map) {
    final v = nested[nestedKey]?.toString().trim();
    if (v != null && v.isNotEmpty) return v;
  }
  final flat = map[flatKey]?.toString().trim();
  return (flat != null && flat.isNotEmpty) ? flat : null;
}

String _addressOf(Map<String, dynamic> map) {
  final delivery = map['delivery_address']?.toString().trim() ?? '';
  if (delivery.isNotEmpty) return delivery;
  return map['address_text']?.toString() ?? '';
}

List<StoreOrderItem> _itemsOf(Map<String, dynamic> map) {
  var raw = map['items'];
  if (raw is! List || raw.isEmpty) raw = map['order_items'];
  if (raw is String) {
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      return const [];
    }
  }
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map) StoreOrderItem.fromMap(Map<String, dynamic>.from(row)),
  ];
}

DateTime? _parseTime(dynamic raw) {
  if (raw == null) return null;
  var text = raw.toString().trim();
  if (text.isEmpty) return null;
  text = text.replaceFirst(' ', 'T');
  if (text.endsWith('+00')) text = '${text}00';
  if (RegExp(r'[+-]\d{2}$').hasMatch(text)) text = '$text:00';
  try {
    return DateTime.parse(text).toLocal();
  } catch (_) {
    return null;
  }
}

int _asInt(dynamic value) {
  if (value is num) return value.round();
  return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
}
