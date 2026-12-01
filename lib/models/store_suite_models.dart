import 'package:sheetal_stores/models/inventory_item.dart';
import 'package:sheetal_stores/models/store_order.dart';

class StoreRider {
  const StoreRider({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.vehicleNumber,
    required this.vehicleType,
    required this.licenceNumber,
    this.panNumber = '',
    required this.address,
    required this.isOnline,
    required this.verificationStatus,
    this.rejectionReason,
    this.createdAt,
    this.deliveriesToday = 0,
    this.totalDeliveries = 0,
    this.activeOrderNumber,
  });

  final String id;
  final String fullName;
  final String phone;
  final String email;
  final String vehicleNumber;
  final String vehicleType;
  final String licenceNumber;
  final String panNumber;
  final String address;
  final bool isOnline;
  final String verificationStatus;
  final String? rejectionReason;
  final DateTime? createdAt;
  final int deliveriesToday;
  final int totalDeliveries;
  final String? activeOrderNumber;

  bool get isApproved => verificationStatus.toLowerCase() == 'approved';
  bool get isPending =>
      verificationStatus.toLowerCase() == 'pending_review' ||
      verificationStatus.toLowerCase() == 'draft';
  bool get isRejected => verificationStatus.toLowerCase() == 'rejected';

  String get dropdownLabel {
    final v = vehicleNumber.trim();
    return v.isNotEmpty ? '$fullName ($v)' : fullName;
  }

  factory StoreRider.fromMap(Map<String, dynamic> map) {
    return StoreRider(
      id: map['id']?.toString() ?? '',
      fullName: map['full_name']?.toString().trim().isNotEmpty == true
          ? map['full_name'].toString().trim()
          : 'Rider',
      phone: map['phone']?.toString().trim() ?? '',
      email: map['email']?.toString().trim() ?? '',
      vehicleNumber: map['vehicle_number']?.toString().trim() ?? '',
      vehicleType: map['vehicle_type']?.toString().trim() ?? 'bike',
      licenceNumber: map['licence_number']?.toString().trim() ?? '',
      panNumber: map['pan_number']?.toString().trim() ?? '',
      address: map['address']?.toString().trim() ?? '',
      isOnline: map['is_online'] == true,
      verificationStatus:
          map['verification_status']?.toString().trim() ?? 'pending_review',
      rejectionReason: map['rejection_reason']?.toString(),
      createdAt: _parseTime(map['created_at']),
      deliveriesToday: _asInt(map['deliveries_today']),
      totalDeliveries: _asInt(map['total_deliveries']),
      activeOrderNumber: map['active_order_number']?.toString(),
    );
  }
}

class RiderDocument {
  const RiderDocument({
    required this.docType,
    required this.fileName,
    required this.publicUrl,
    required this.storagePath,
    this.uploadedAt,
  });

  final String docType;
  final String fileName;
  final String publicUrl;
  final String storagePath;
  final DateTime? uploadedAt;

  String get label {
    switch (docType.toLowerCase()) {
      case 'driving_licence':
        return 'Driving Licence';
      case 'rc':
        return 'Vehicle RC';
      case 'aadhaar':
        return 'Aadhaar / ID Proof';
      case 'pan':
        return 'PAN Card';
      case 'insurance':
        return 'Vehicle Insurance';
      case 'profile_photo':
        return 'Profile Photo';
      default:
        return docType;
    }
  }

  factory RiderDocument.fromMap(Map<String, dynamic> map) {
    return RiderDocument(
      docType: map['doc_type']?.toString().trim() ?? 'other',
      fileName: map['file_name']?.toString().trim() ?? '',
      publicUrl: map['public_url']?.toString().trim() ?? '',
      storagePath: map['storage_path']?.toString().trim() ?? '',
      uploadedAt: _parseTime(map['uploaded_at'] ?? map['created_at']),
    );
  }
}

class OrderExtras {
  const OrderExtras({
    required this.customerOrdersCount,
    this.driverName,
    this.driverPhone,
    this.driverVehicleNumber,
  });

  final int customerOrdersCount;
  final String? driverName;
  final String? driverPhone;
  final String? driverVehicleNumber;

  factory OrderExtras.fromMap(Map<String, dynamic> map) {
    String? clean(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty || s == 'null') ? null : s;
    }

    return OrderExtras(
      customerOrdersCount: _asInt(map['customer_orders_count']),
      driverName: clean(map['driver_name']),
      driverPhone: clean(map['driver_phone']),
      driverVehicleNumber: clean(map['driver_vehicle_number']),
    );
  }
}

class StockLogEntry {
  const StockLogEntry({
    required this.id,
    required this.scanCode,
    required this.productId,
    required this.productName,
    required this.category,
    required this.deltaQty,
    required this.previousQty,
    required this.newQty,
    required this.scannedByName,
    required this.source,
    required this.createdAt,
  });

  final int id;
  final String scanCode;
  final int productId;
  final String productName;
  final String category;
  final int deltaQty;
  final int previousQty;
  final int newQty;
  final String scannedByName;
  final String source;
  final DateTime createdAt;

  factory StockLogEntry.fromMap(Map<String, dynamic> map) {
    return StockLogEntry(
      id: _asInt(map['id']),
      scanCode: map['scan_code']?.toString() ?? '',
      productId: _asInt(map['product_id']),
      productName: map['product_name']?.toString() ?? 'Product',
      category: map['category']?.toString() ?? '',
      deltaQty: _asInt(map['delta_qty']),
      previousQty: _asInt(map['previous_qty']),
      newQty: _asInt(map['new_qty']),
      scannedByName: map['scanned_by_name']?.toString() ?? 'Store Staff',
      source: map['source']?.toString() ?? 'Store Inward',
      createdAt: _parseTime(map['created_at']) ?? DateTime.now(),
    );
  }
}

class TeamMember {
  const TeamMember({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.isActive,
    required this.isCurrentUser,
    this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final String phone;
  final bool isActive;
  final bool isCurrentUser;
  final DateTime? createdAt;

  factory TeamMember.fromMap(Map<String, dynamic> map) {
    return TeamMember(
      id: map['id']?.toString() ?? '',
      fullName: map['full_name']?.toString().trim().isNotEmpty == true
          ? map['full_name'].toString().trim()
          : 'Store Manager',
      email: map['email']?.toString() ?? '',
      phone: map['phone']?.toString() ?? '',
      isActive: map['is_active'] == true,
      isCurrentUser: map['is_current_user'] == true,
      createdAt: _parseTime(map['created_at']),
    );
  }
}

class HourlyOrderBucket {
  const HourlyOrderBucket({required this.hour, required this.count});

  final int hour;
  final int count;

  String get shortLabel {
    if (hour == 0) return '12AM';
    if (hour < 12) return '${hour}AM';
    if (hour == 12) return '12PM';
    return '${hour - 12}PM';
  }

  factory HourlyOrderBucket.fromMap(Map<String, dynamic> map) {
    return HourlyOrderBucket(
      hour: _asInt(map['hour']),
      count: _asInt(map['count']),
    );
  }
}

class ReportsSnapshot {
  const ReportsSnapshot({
    required this.ordersToday,
    required this.ordersYesterday,
    required this.preparingCount,
    required this.readyCount,
    required this.pickedUpCount,
    required this.deliveredToday,
    required this.revenueToday,
    required this.fulfillmentRate,
    required this.activeRiders,
    required this.totalRiders,
    required this.pendingRiders,
    required this.activeStaff,
    required this.totalStaff,
    required this.stockSummary,
    required this.stockPreview,
    required this.ordersByHour,
    required this.recentOrders,
  });

  final int ordersToday;
  final int ordersYesterday;
  final int preparingCount;
  final int readyCount;
  final int pickedUpCount;
  final int deliveredToday;
  final int revenueToday;
  final double fulfillmentRate;
  final int activeRiders;
  final int totalRiders;
  final int pendingRiders;
  final int activeStaff;
  final int totalStaff;
  final InventorySummary stockSummary;
  final List<InventoryItem> stockPreview;
  final List<HourlyOrderBucket> ordersByHour;
  final List<StoreOrder> recentOrders;

  double? get ordersDeltaPct {
    if (ordersYesterday <= 0) return null;
    return ((ordersToday - ordersYesterday) * 100.0) / ordersYesterday;
  }

  factory ReportsSnapshot.fromMap(Map<String, dynamic> map) {
    final stockMap = map['stock_summary'] is Map
        ? Map<String, dynamic>.from(map['stock_summary'] as Map)
        : const <String, dynamic>{};
    return ReportsSnapshot(
      ordersToday: _asInt(map['orders_today']),
      ordersYesterday: _asInt(map['orders_yesterday']),
      preparingCount: _asInt(map['preparing_count']),
      readyCount: _asInt(map['ready_count']),
      pickedUpCount: _asInt(map['picked_up_count']),
      deliveredToday: _asInt(map['delivered_today']),
      revenueToday: _asInt(map['revenue_today']),
      fulfillmentRate: _asDouble(map['fulfillment_rate']),
      activeRiders: _asInt(map['active_riders']),
      totalRiders: _asInt(map['total_riders']),
      pendingRiders: _asInt(map['pending_riders']),
      activeStaff: _asInt(map['active_staff']),
      totalStaff: _asInt(map['total_staff']),
      stockSummary: InventorySummary.fromMap(stockMap),
      stockPreview: [
        for (final row in (map['stock_preview'] as List? ?? const []))
          if (row is Map) InventoryItem.fromMap(Map<String, dynamic>.from(row)),
      ],
      ordersByHour: [
        for (final row in (map['orders_by_hour'] as List? ?? const []))
          if (row is Map)
            HourlyOrderBucket.fromMap(Map<String, dynamic>.from(row)),
      ],
      recentOrders: [
        for (final row in (map['recent_orders'] as List? ?? const []))
          if (row is Map) StoreOrder.fromMap(Map<String, dynamic>.from(row)),
      ],
    );
  }
}

class DailyOrderPoint {
  const DailyOrderPoint({
    required this.day,
    required this.orders,
    required this.revenue,
  });

  final DateTime day;
  final int orders;
  final int revenue;

  factory DailyOrderPoint.fromMap(Map<String, dynamic> map) {
    return DailyOrderPoint(
      day: _parseTime(map['day']) ?? DateTime.now(),
      orders: _asInt(map['orders']),
      revenue: _asInt(map['revenue']),
    );
  }
}

class StoreAnalytics {
  const StoreAnalytics({
    required this.days,
    required this.totalRevenue,
    required this.prevRevenue,
    required this.totalOrders,
    required this.deliveredOrders,
    required this.cancelledOrders,
    required this.rejectedOrders,
    required this.avgOrderValue,
    required this.prevAvgOrderValue,
    required this.fulfillmentRate,
    required this.dailyTrend,
  });

  final int days;
  final int totalRevenue;
  final int prevRevenue;
  final int totalOrders;
  final int deliveredOrders;
  final int cancelledOrders;
  final int rejectedOrders;
  final int avgOrderValue;
  final int prevAvgOrderValue;
  final double fulfillmentRate;
  final List<DailyOrderPoint> dailyTrend;

  double? get revenueDeltaPct {
    if (prevRevenue <= 0) return null;
    return ((totalRevenue - prevRevenue) * 100.0) / prevRevenue;
  }

  double? get aovDeltaPct {
    if (prevAvgOrderValue <= 0) return null;
    return ((avgOrderValue - prevAvgOrderValue) * 100.0) / prevAvgOrderValue;
  }

  factory StoreAnalytics.fromMap(Map<String, dynamic> map) {
    return StoreAnalytics(
      days: _asInt(map['days']),
      totalRevenue: _asInt(map['total_revenue']),
      prevRevenue: _asInt(map['prev_revenue']),
      totalOrders: _asInt(map['total_orders']),
      deliveredOrders: _asInt(map['delivered_orders']),
      cancelledOrders: _asInt(map['cancelled_orders']),
      rejectedOrders: _asInt(map['rejected_orders']),
      avgOrderValue: _asInt(map['avg_order_value']),
      prevAvgOrderValue: _asInt(map['prev_avg_order_value']),
      fulfillmentRate: _asDouble(map['fulfillment_rate']),
      dailyTrend: [
        for (final row in (map['daily_trend'] as List? ?? const []))
          if (row is Map)
            DailyOrderPoint.fromMap(Map<String, dynamic>.from(row)),
      ],
    );
  }
}

class TopProductSale {
  const TopProductSale({
    required this.productId,
    required this.name,
    required this.category,
    required this.unitPrice,
    required this.unitsSold,
    required this.revenue,
    required this.stockQty,
  });

  final int productId;
  final String name;
  final String category;
  final int unitPrice;
  final int unitsSold;
  final int revenue;
  final int stockQty;

  factory TopProductSale.fromMap(Map<String, dynamic> map) {
    return TopProductSale(
      productId: _asInt(map['product_id']),
      name: map['name']?.toString() ?? 'Product',
      category: map['category']?.toString() ?? '',
      unitPrice: _asInt(map['unit_price']),
      unitsSold: _asInt(map['units_sold']),
      revenue: _asInt(map['revenue']),
      stockQty: _asInt(map['stock_qty']),
    );
  }
}

class TopProductsReport {
  const TopProductsReport({
    required this.totalUnits,
    required this.totalRevenue,
    required this.categories,
    required this.items,
  });

  final int totalUnits;
  final int totalRevenue;
  final List<String> categories;
  final List<TopProductSale> items;

  factory TopProductsReport.fromMap(Map<String, dynamic> map) {
    return TopProductsReport(
      totalUnits: _asInt(map['total_units']),
      totalRevenue: _asInt(map['total_revenue']),
      categories: [
        for (final c in (map['categories'] as List? ?? const []))
          if (c != null && c.toString().trim().isNotEmpty) c.toString().trim(),
      ],
      items: [
        for (final row in (map['items'] as List? ?? const []))
          if (row is Map)
            TopProductSale.fromMap(Map<String, dynamic>.from(row)),
      ],
    );
  }
}

int _asInt(dynamic value) {
  if (value is num) return value.round();
  return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
}

double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime? _parseTime(dynamic raw) {
  if (raw == null) return null;
  return DateTime.tryParse(raw.toString())?.toLocal();
}
