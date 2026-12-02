// স্টক, বিক্রি ও কাস্টমারের মডেল (P0 — 360° শপ সিস্টেমের ডেটা কোর)।
//
// নিয়ম:
// - কোনো বানানো হার/টাকা/টার্গেট নেই — সব মান ব্যবহারকারী বসাবেন।
// - fromJson সবসময় defensive: পুরোনো (v1) ব্যাকআপে না-থাকা কী
//   থাকলে ডিফল্ট মান বসে, কখনো throw করে না।

enum StockStatus { inStock, sold, returned }

extension StockStatusX on StockStatus {
  String get labelBn => switch (this) {
        StockStatus.inStock => 'স্টকে আছে',
        StockStatus.sold => 'বিক্রি হয়েছে',
        StockStatus.returned => 'ফেরত',
      };
  String get labelEn => switch (this) {
        StockStatus.inStock => 'In stock',
        StockStatus.sold => 'Sold',
        StockStatus.returned => 'Returned',
      };
}

enum SaleType { cash, emi }

extension SaleTypeX on SaleType {
  String get labelBn => switch (this) {
        SaleType.cash => 'নগদ',
        SaleType.emi => 'কিস্তি',
      };
  String get labelEn => switch (this) {
        SaleType.cash => 'Cash',
        SaleType.emi => 'EMI',
      };
}

String _s(dynamic v, [String d = '']) =>
    v == null ? d : v.toString();
double _d(dynamic v, [double d = 0]) {
  if (v == null) return d;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? d;
}

int _i(dynamic v, [int d = 0]) {
  if (v == null) return d;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? d;
}
DateTime _dt(dynamic v) {
  if (v == null) return DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? DateTime.now();
}

T _enum<T>(List<T> values, dynamic raw, T fallback) {
  if (raw == null) return fallback;
  for (final v in values) {
    if ((v as Enum).name == raw.toString()) return v;
  }
  return fallback;
}

/// গুদাম/দোকানের স্টকে থাকা একটি মোবাইল (IMEI দিয়ে চিহ্নিত)।
class StockItem {
  final String id;
  final String brandId;
  final String model;
  final String imei;
  final double cost;
  final String supplier;
  final DateTime stockInDate;
  final StockStatus status;
  final String saleId;

  const StockItem({
    required this.id,
    required this.brandId,
    this.model = '',
    required this.imei,
    this.cost = 0,
    this.supplier = '',
    required this.stockInDate,
    this.status = StockStatus.inStock,
    this.saleId = '',
  });

  StockItem copyWith({
    String? brandId,
    String? model,
    String? imei,
    double? cost,
    String? supplier,
    DateTime? stockInDate,
    StockStatus? status,
    String? saleId,
    bool clearSaleId = false,
  }) =>
      StockItem(
        id: id,
        brandId: brandId ?? this.brandId,
        model: model ?? this.model,
        imei: imei ?? this.imei,
        cost: cost ?? this.cost,
        supplier: supplier ?? this.supplier,
        stockInDate: stockInDate ?? this.stockInDate,
        status: status ?? this.status,
        saleId: clearSaleId ? '' : (saleId ?? this.saleId),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brandId': brandId,
        'model': model,
        'imei': imei,
        'cost': cost,
        'supplier': supplier,
        'stockInDate': stockInDate.toIso8601String(),
        'status': status.name,
        'saleId': saleId,
      };

  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
        id: _s(j['id']),
        brandId: _s(j['brandId']),
        model: _s(j['model']),
        imei: _s(j['imei']),
        cost: _d(j['cost']),
        supplier: _s(j['supplier']),
        stockInDate: _dt(j['stockInDate']),
        status: _enum(StockStatus.values, j['status'], StockStatus.inStock),
        saleId: _s(j['saleId']),
      );
}

/// একটি বিক্রির রেকর্ড — নগদ বা কিস্তি।
/// কিস্তি হলে installmentSaleId দিয়ে কিস্তি-বিক্রির সঙ্গে যুক্ত হয়;
/// ক্রেতার কিস্তি আদায় করা ফাইন্যান্স কোম্পানির দায়িত্ব — এই
/// অ্যাপ তা ট্র্যাক করে না।
/// shopId/staffId/retailerId/customerId: দোকান/স্টাফ/রিটেইলার/
/// কাস্টমার টেবিলের সঙ্গে যুক্তি — না থাকলে '' (পুরোনো সারিতে '')।
class SaleRecord {
  final String id;
  final String brandId;
  final String model;
  final String imei;
  final String customerName;
  final String customerPhone;
  final DateTime saleDate;
  final SaleType saleType;
  final double totalPrice;
  final double amountPaid;
  final String partnerId;
  final String installmentSaleId;
  final String stockItemId;
  final String note;
  final String shopId;
  final String staffId;
  final String retailerId;
  final String customerId;

  /// এই বিক্রির ক্রয়মূল্যের স্ন্যাপশট/ওভাররাইড (টাকা)।
  /// null = অজানা — কখনো ০ ধরা হয় না (cost ≤ ০ মানেই
  /// অজানা, profit_calc.dart দেখুন)। স্টকের cost থেকে
  /// আলাদা: বিক্রির সময়ের ক্রয়মূল্য এখানে আটকে থাকে,
  /// পরে স্টকের cost বদলালেও বিক্রির লাভ বদলায় না।
  final double? costPrice;

  const SaleRecord({
    required this.id,
    required this.brandId,
    this.model = '',
    this.imei = '',
    this.customerName = '',
    this.customerPhone = '',
    required this.saleDate,
    this.saleType = SaleType.cash,
    this.totalPrice = 0,
    this.amountPaid = 0,
    this.partnerId = '',
    this.installmentSaleId = '',
    this.stockItemId = '',
    this.note = '',
    this.shopId = '',
    this.staffId = '',
    this.retailerId = '',
    this.customerId = '',
    this.costPrice,
  });

  /// বিক্রির মাস ('yyyy-MM') — টার্গেটের অর্জন হিসাবের জন্য।
  String get month =>
      '${saleDate.year.toString().padLeft(4, '0')}-'
      '${saleDate.month.toString().padLeft(2, '0')}';

  /// বাকি টাকা = মোট দাম - পরিশোধ (নগদে আংশিক, EMI-তে ডাউন পেমেন্ট বাদে)।
  double get outstanding => (totalPrice - amountPaid).clamp(0, 1e12);

  SaleRecord copyWith({
    String? brandId,
    String? model,
    String? imei,
    String? customerName,
    String? customerPhone,
    DateTime? saleDate,
    SaleType? saleType,
    double? totalPrice,
    double? amountPaid,
    String? partnerId,
    String? installmentSaleId,
    String? stockItemId,
    String? note,
    String? shopId,
    String? staffId,
    String? retailerId,
    String? customerId,
    double? costPrice,
    bool clearCostPrice = false,
  }) =>
      SaleRecord(
        id: id,
        brandId: brandId ?? this.brandId,
        model: model ?? this.model,
        imei: imei ?? this.imei,
        customerName: customerName ?? this.customerName,
        customerPhone: customerPhone ?? this.customerPhone,
        saleDate: saleDate ?? this.saleDate,
        saleType: saleType ?? this.saleType,
        totalPrice: totalPrice ?? this.totalPrice,
        amountPaid: amountPaid ?? this.amountPaid,
        partnerId: partnerId ?? this.partnerId,
        installmentSaleId: installmentSaleId ?? this.installmentSaleId,
        stockItemId: stockItemId ?? this.stockItemId,
        note: note ?? this.note,
        shopId: shopId ?? this.shopId,
        staffId: staffId ?? this.staffId,
        retailerId: retailerId ?? this.retailerId,
        customerId: customerId ?? this.customerId,
        costPrice:
            clearCostPrice ? null : (costPrice ?? this.costPrice),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brandId': brandId,
        'model': model,
        'imei': imei,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'saleDate': saleDate.toIso8601String(),
        'saleType': saleType.name,
        'totalPrice': totalPrice,
        'amountPaid': amountPaid,
        'partnerId': partnerId,
        'installmentSaleId': installmentSaleId,
        'stockItemId': stockItemId,
        'note': note,
        'shopId': shopId,
        'staffId': staffId,
        'retailerId': retailerId,
        'customerId': customerId,
        'costPrice': costPrice,
      };

  factory SaleRecord.fromJson(Map<String, dynamic> j) => SaleRecord(
        id: _s(j['id']),
        brandId: _s(j['brandId']),
        model: _s(j['model']),
        imei: _s(j['imei']),
        customerName: _s(j['customerName']),
        customerPhone: _s(j['customerPhone']),
        saleDate: _dt(j['saleDate']),
        saleType: _enum(SaleType.values, j['saleType'], SaleType.cash),
        totalPrice: _d(j['totalPrice']),
        amountPaid: _d(j['amountPaid']),
        partnerId: _s(j['partnerId']),
        installmentSaleId: _s(j['installmentSaleId']),
        stockItemId: _s(j['stockItemId']),
        note: _s(j['note']),
        shopId: _s(j['shopId']),
        staffId: _s(j['staffId']),
        retailerId: _s(j['retailerId']),
        customerId: _s(j['customerId']),
        // পুরোনো ব্যাকআপে 'costPrice' কী নেই — তখন null (অজানা)।
        // ০ বা ঋণাত্মক মানও অজানা ধরা হয়, কখনো ০ খরচ নয়।
        costPrice: j['costPrice'] == null
            ? null
            : ((_d(j['costPrice']) > 0) ? _d(j['costPrice']) : null),
      );
}

/// ক্রেতা — ফোন নম্বর দিয়ে চেনা হয় (একই ফোনে একটাই রেকর্ড)।
class Customer {
  final String id;
  final String name;
  final String phone;
  final String nid;
  final DateTime createdAt;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.nid = '',
    required this.createdAt,
  });

  Customer copyWith({String? name, String? phone, String? nid}) =>
      Customer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        nid: nid ?? this.nid,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'nid': nid,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
        id: _s(j['id']),
        name: _s(j['name']),
        phone: _s(j['phone']),
        nid: _s(j['nid']),
        createdAt: _dt(j['createdAt']),
      );
}
