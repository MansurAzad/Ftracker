// দোকান, স্টাফ ও রিটেইলারের মডেল (Phase 2 — ডিরেক্টরি)।
//
// নিয়ম: কোনো বানানো নাম/ফোন/ঠিকানা নেই — সব মান ব্যবহারকারী বসাবেন।
// fromJson সবসময় defensive: পুরোনো ব্যাকআপে না-থাকা কী থাকলে
// ডিফল্ট মান বসে, কখনো throw করে না।

String _s(dynamic v, [String d = '']) => v == null ? d : v.toString();

DateTime _dt(dynamic v) {
  if (v == null) return DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? DateTime.now();
}

/// ব্র্যান্ড শপ — একটি ব্র্যান্ডের দোকান (brandId দিয়ে ব্র্যান্ডের সঙ্গে যুক্ত)।
class Shop {
  final String id;
  final String name;
  final String brandId;
  final String address;
  final String phone;
  final DateTime createdAt;

  const Shop({
    required this.id,
    required this.name,
    this.brandId = '',
    this.address = '',
    this.phone = '',
    required this.createdAt,
  });

  Shop copyWith({
    String? name,
    String? brandId,
    String? address,
    String? phone,
  }) =>
      Shop(
        id: id,
        name: name ?? this.name,
        brandId: brandId ?? this.brandId,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'brandId': brandId,
        'address': address,
        'phone': phone,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Shop.fromJson(Map<String, dynamic> j) => Shop(
        id: _s(j['id']),
        name: _s(j['name']),
        brandId: _s(j['brandId']),
        address: _s(j['address']),
        phone: _s(j['phone']),
        createdAt: _dt(j['createdAt']),
      );
}

/// দোকানের স্টাফ — shopId দিয়ে দোকানের সঙ্গে যুক্ত।
/// role ব্যবহারকারীর লেখা পদবি (যেমন: ম্যানেজার / সেলসম্যান)।
class StaffMember {
  final String id;
  final String name;
  final String phone;
  final String shopId;
  final String role;
  final DateTime createdAt;

  const StaffMember({
    required this.id,
    required this.name,
    this.phone = '',
    this.shopId = '',
    this.role = '',
    required this.createdAt,
  });

  StaffMember copyWith({
    String? name,
    String? phone,
    String? shopId,
    String? role,
  }) =>
      StaffMember(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        shopId: shopId ?? this.shopId,
        role: role ?? this.role,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'shopId': shopId,
        'role': role,
        'createdAt': createdAt.toIso8601String(),
      };

  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        id: _s(j['id']),
        name: _s(j['name']),
        phone: _s(j['phone']),
        shopId: _s(j['shopId']),
        role: _s(j['role']),
        createdAt: _dt(j['createdAt']),
      );
}

/// রিটেইলার — দোকান থেকে মোবাইল নিয়ে বিক্রি করা খুচরা বিক্রেতা।
/// shop: রিটেইলারের দোকানের নাম (লেখা মান, কোনো id নয়)।
class Retailer {
  final String id;
  final String name;
  final String phone;
  final String shop;
  final String area;
  final DateTime createdAt;

  const Retailer({
    required this.id,
    required this.name,
    this.phone = '',
    this.shop = '',
    this.area = '',
    required this.createdAt,
  });

  Retailer copyWith({
    String? name,
    String? phone,
    String? shop,
    String? area,
  }) =>
      Retailer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        shop: shop ?? this.shop,
        area: area ?? this.area,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'shop': shop,
        'area': area,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Retailer.fromJson(Map<String, dynamic> j) => Retailer(
        id: _s(j['id']),
        name: _s(j['name']),
        phone: _s(j['phone']),
        shop: _s(j['shop']),
        area: _s(j['area']),
        createdAt: _dt(j['createdAt']),
      );
}
