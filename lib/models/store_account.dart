class StoreAccount {
  const StoreAccount({
    required this.id,
    required this.fullName,
    required this.warehouseId,
    required this.warehouseCode,
    required this.warehouseName,
    required this.warehouseAddress,
    required this.warehouseCity,
    required this.warehousePhone,
    required this.autoAccept,
    this.gstin,
    this.phone,
    this.email,
    this.isActive = true,
    this.warehouseAvailable = true,
  });

  final String id;
  final String fullName;
  final String? phone;
  final String? email;
  final bool isActive;
  final String warehouseId;
  final String warehouseCode;
  final String warehouseName;
  final String warehouseAddress;
  final String warehouseCity;
  final String warehousePhone;
  final String? gstin;
  final bool autoAccept;

  /// Same as admin Active/Inactive — `warehouses.is_active`.
  final bool warehouseAvailable;

  String get firstName {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? 'Store' : parts.first;
  }

  StoreAccount copyWith({
    bool? autoAccept,
    bool? warehouseAvailable,
  }) {
    return StoreAccount(
      id: id,
      fullName: fullName,
      phone: phone,
      email: email,
      isActive: isActive,
      warehouseId: warehouseId,
      warehouseCode: warehouseCode,
      warehouseName: warehouseName,
      warehouseAddress: warehouseAddress,
      warehouseCity: warehouseCity,
      warehousePhone: warehousePhone,
      gstin: gstin,
      autoAccept: autoAccept ?? this.autoAccept,
      warehouseAvailable: warehouseAvailable ?? this.warehouseAvailable,
    );
  }

  factory StoreAccount.fromMap(Map<String, dynamic> map) {
    final warehouse = map['warehouses'];
    final Map<String, dynamic> wh;
    if (warehouse is Map) {
      wh = Map<String, dynamic>.from(warehouse);
    } else if (warehouse is List && warehouse.isNotEmpty && warehouse.first is Map) {
      wh = Map<String, dynamic>.from(warehouse.first as Map);
    } else {
      wh = const {};
    }
    return StoreAccount(
      id: map['id']?.toString() ?? '',
      fullName: map['full_name']?.toString() ?? 'Store staff',
      phone: map['phone']?.toString(),
      email: map['email']?.toString(),
      isActive: map['is_active'] != false,
      warehouseId: map['warehouse_id']?.toString() ?? wh['id']?.toString() ?? '',
      warehouseCode: wh['code']?.toString() ?? '',
      warehouseName: wh['name']?.toString() ?? 'Sheetal Store',
      warehouseAddress: wh['address']?.toString() ?? '',
      warehouseCity: wh['city']?.toString() ?? '',
      warehousePhone: wh['phone']?.toString() ?? '',
      gstin: wh['gstin']?.toString(),
      autoAccept: wh['auto_accept'] == true,
      warehouseAvailable: wh['is_active'] != false,
    );
  }
}
