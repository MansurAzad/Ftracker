// অ্যাপ ব্যবহারকারী (P2 — মাল্টি-ইউজার PIN)।
//
// প্রতিটি ব্যবহারকারীর নিজের PIN থাকে — PIN-এর হ্যাশ ও সল্ট
// users টেবিলে থাকে (আগের একক PIN SharedPreferences-এ থাকত;
// প্রথমবার লোডে সেটি অ্যাডমিন ব্যবহারকারীতে মাইগ্রেট হয় —
// LockProvider দেখুন)।
//
// নিয়ম: কোনো বানানো নাম/পিন নেই — সব মান ব্যবহারকারী বসাবেন।
// fromMap/fromJson সবসময় defensive: পুরোনো ব্যাকআপে না-থাকা
// কী থাকলে ডিফল্ট মান বসে, কখনো throw করে না।

String _s(dynamic v, [String d = '']) => v == null ? d : v.toString();

int _i(dynamic v, [int d = 0]) {
  if (v == null) return d;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? d;
}

DateTime _dt(dynamic v) {
  if (v == null) return DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? DateTime.now();
}

/// ব্যবহারকারীর ভূমিকা — অনুমতি AppUser-এর getter-গুলোতে।
enum Role {
  admin,
  manager,
  staff;

  /// ডাটাবেজ/ব্যাকআপের স্ট্রিং থেকে ভূমিকা; অচেনা মান হলে staff।
  static Role fromName(String? name) {
    switch (name) {
      case 'admin':
      case 'Admin':
        return Role.admin;
      case 'manager':
      case 'Manager':
        return Role.manager;
      default:
        return Role.staff;
    }
  }

  /// বাংলায় ভূমিকার নাম।
  String get labelBn {
    switch (this) {
      case Role.admin:
        return 'অ্যাডমিন';
      case Role.manager:
        return 'ম্যানেজার';
      case Role.staff:
        return 'স্টাফ';
    }
  }
}

class AppUser {
  final String id;
  final String name;
  final Role role;

  /// PIN-এর হ্যাশ (base64) — খালি থাকলে এই ব্যবহারকারীর
  /// কোনো PIN নেই (PIN ছাড়াই ঢোকা যায়)।
  final String pinHash;

  /// PIN-এর সল্ট (base64)।
  final String pinSalt;

  /// এই ব্যবহারকারী কোন দোকানের (shopId) — খালি মানে সব দোকান।
  final String? shopId;

  /// নিষ্ক্রিয় ব্যবহারকারী লক স্ক্রিনে দেখা যায় না।
  final bool isActive;
  final DateTime createdAt;

  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.pinHash = '',
    this.pinSalt = '',
    this.shopId,
    this.isActive = true,
    required this.createdAt,
  });

  /// এই ব্যবহারকারীর PIN সেট করা আছে কি না।
  bool get hasPin => pinHash.isNotEmpty && pinSalt.isNotEmpty;

  /// অনুমতি — শুধু অ্যাডমিন ও ম্যানেজার মুছতে পারে।
  bool get canDelete => role == Role.admin || role == Role.manager;

  /// অনুমতি — ব্যাকআপ তৈরি / রিস্টোর: অ্যাডমিন ও ম্যানেজার।
  bool get canBackupRestore =>
      role == Role.admin || role == Role.manager;

  /// অনুমতি — ব্যবহারকারী যোগ/বদল/নিষ্ক্রিয় করা: শুধু অ্যাডমিন।
  bool get canManageUsers => role == Role.admin;

  /// অনুমতি — সেটিংস বদলানো: অ্যাডমিন ও ম্যানেজার।
  bool get canChangeSettings =>
      role == Role.admin || role == Role.manager;

  AppUser copyWith({
    String? name,
    Role? role,
    String? pinHash,
    String? pinSalt,
    String? shopId,
    bool? isActive,
  }) =>
      AppUser(
        id: id,
        name: name ?? this.name,
        role: role ?? this.role,
        pinHash: pinHash ?? this.pinHash,
        pinSalt: pinSalt ?? this.pinSalt,
        shopId: shopId ?? this.shopId,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt,
      );

  /// ডাটাবেজের সারি (snake_case কলাম) থেকে।
  factory AppUser.fromMap(Map<String, dynamic> m) => AppUser(
        id: _s(m['id']),
        name: _s(m['name']),
        role: Role.fromName(_s(m['role'], 'staff')),
        pinHash: _s(m['pin_hash']),
        pinSalt: _s(m['pin_salt']),
        shopId: (m['shop_id'] as String?)?.isEmpty == true
            ? null
            : m['shop_id'] as String?,
        isActive: _i(m['is_active'], 1) != 0,
        createdAt: _dt(m['created_at']),
      );

  /// ডাটাবেজের সারিতে লেখার ম্যাপ (snake_case কলাম)।
  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'role': role.name,
        'pin_hash': pinHash,
        'pin_salt': pinSalt,
        'shop_id': shopId,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  /// ব্যাকআপ JSON (camelCase কী) থেকে — fromMap-এই কাজ করে।
  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser.fromMap({
        'id': j['id'],
        'name': j['name'],
        'role': j['role'],
        'pin_hash': j['pinHash'],
        'pin_salt': j['pinSalt'],
        'shop_id': j['shopId'],
        'is_active': j['isActive'] == null
            ? 1
            : (j['isActive'] == true ? 1 : 0),
        'created_at': j['createdAt'],
      });

  /// ব্যাকআপ JSON-এ লেখার ম্যাপ (camelCase কী)।
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role.name,
        'pinHash': pinHash,
        'pinSalt': pinSalt,
        'shopId': shopId,
        'isActive': isActive,
        'createdAt': createdAt.toIso8601String(),
      };
}
