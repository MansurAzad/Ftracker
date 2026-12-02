// ব্যাংক অ্যাকাউন্ট (P2 — ক্যাশ বুক)।
//
// দোকানের ব্যাংক অ্যাকাউন্টের তালিকা — ক্যাশ বইয়ের ব্যাংক
// ডিপোজিট কোন অ্যাকাউন্টে গেল, তা মেলাতে কাজে লাগে।
// openingBalance: অ্যাকাউন্ট খোলার সময়ের জমা (পূর্ণ টাকা)।
//
// fromJson সবসময় defensive: পুরোনো ব্যাকআপে না-থাকা কী থাকলে
// ডিফল্ট মান বসে, কখনো throw করে না।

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

class BankAccount {
  final String id;
  final String name;
  final String bankName;
  final String accountNo;

  /// অ্যাকাউন্ট খোলার সময়ের জমা (পূর্ণ টাকা)।
  final int openingBalance;
  final bool isActive;
  final DateTime createdAt;

  const BankAccount({
    required this.id,
    required this.name,
    this.bankName = '',
    this.accountNo = '',
    this.openingBalance = 0,
    this.isActive = true,
    required this.createdAt,
  });

  BankAccount copyWith({
    String? name,
    String? bankName,
    String? accountNo,
    int? openingBalance,
    bool? isActive,
  }) =>
      BankAccount(
        id: id,
        name: name ?? this.name,
        bankName: bankName ?? this.bankName,
        accountNo: accountNo ?? this.accountNo,
        openingBalance: openingBalance ?? this.openingBalance,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt,
      );

  /// ডাটাবেজের সারি (snake_case কলাম) থেকে।
  factory BankAccount.fromMap(Map<String, dynamic> m) => BankAccount(
        id: _s(m['id']),
        name: _s(m['name']),
        bankName: _s(m['bank_name']),
        accountNo: _s(m['account_no']),
        openingBalance: _i(m['opening_balance']),
        isActive: _i(m['is_active'], 1) != 0,
        createdAt: _dt(m['created_at']),
      );

  /// ডাটাবেজের সারিতে লেখার ম্যাপ (snake_case কলাম)।
  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'bank_name': bankName,
        'account_no': accountNo,
        'opening_balance': openingBalance,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  /// ব্যাকআপ JSON (camelCase কী) থেকে।
  factory BankAccount.fromJson(Map<String, dynamic> j) =>
      BankAccount.fromMap({
        'id': j['id'],
        'name': j['name'],
        'bank_name': j['bankName'],
        'account_no': j['accountNo'],
        'opening_balance': j['openingBalance'],
        'is_active':
            j['isActive'] == null ? 1 : (j['isActive'] == true ? 1 : 0),
        'created_at': j['createdAt'],
      });

  /// ব্যাকআপ JSON-এ লেখার ম্যাপ (camelCase কী)।
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'bankName': bankName,
        'accountNo': accountNo,
        'openingBalance': openingBalance,
        'isActive': isActive,
        'createdAt': createdAt.toIso8601String(),
      };
}
