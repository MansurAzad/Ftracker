// ক্যাশ বইয়ের এন্ট্রি (P2 — ক্যাশ বুক)।
//
// জমা (joma) / খরচ (khoroch) — প্রতিটি লাইনে তারিখ, বিভাগ
// (ব্র্যান্ডের id বা 'other'), টাকা ও নোট থাকে। ব্যাংক ডিপোজিট
// (isBankDeposit) খরচের হিসাবে ধরা হয় না — সেটি শুধু টাকা
// ব্যাংকে জমার রেকর্ড। linkedSaleId / linkedReceiptId দিয়ে
// কোনো বিক্রি বা সেটেলমেন্ট রিসিটের সঙ্গে যুক্ত করা যায়।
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

/// ক্যাশ বইয়ের লাইনের ধরন।
enum CashBookEntryType {
  joma,
  khoroch;

  static CashBookEntryType fromName(String? name) =>
      name == 'khoroch' ? CashBookEntryType.khoroch : CashBookEntryType.joma;

  String get labelBn =>
      this == CashBookEntryType.joma ? 'জমা' : 'খরচ';
}

class CashBookEntry {
  final String id;

  /// লাইনের তারিখ (শুধু তারিখের অংশ ব্যবহার হয়)।
  final DateTime entryDate;
  final CashBookEntryType type;

  /// বিভাগ: ব্র্যান্ডের id (vivo/oppo/…) বা 'other'।
  final String category;

  /// টাকা (পয়সা নয় — পূর্ণ টাকা)।
  final int amount;
  final String note;

  /// ব্যাংক ডিপোজিট হলে true — খরচের হিসাবে ধরা হয় না।
  final bool isBankDeposit;

  /// যুক্ত বিক্রির id (sales / installment_sales) — না থাকলে null।
  final String? linkedSaleId;

  /// যুক্ত সেটেলমেন্ট রিসিটের id — না থাকলে null।
  final String? linkedReceiptId;
  final DateTime createdAt;

  const CashBookEntry({
    required this.id,
    required this.entryDate,
    required this.type,
    this.category = 'other',
    this.amount = 0,
    this.note = '',
    this.isBankDeposit = false,
    this.linkedSaleId,
    this.linkedReceiptId,
    required this.createdAt,
  });

  CashBookEntry copyWith({
    DateTime? entryDate,
    CashBookEntryType? type,
    String? category,
    int? amount,
    String? note,
    bool? isBankDeposit,
    String? linkedSaleId,
    String? linkedReceiptId,
  }) =>
      CashBookEntry(
        id: id,
        entryDate: entryDate ?? this.entryDate,
        type: type ?? this.type,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        isBankDeposit: isBankDeposit ?? this.isBankDeposit,
        linkedSaleId: linkedSaleId ?? this.linkedSaleId,
        linkedReceiptId: linkedReceiptId ?? this.linkedReceiptId,
        createdAt: createdAt,
      );

  /// ডাটাবেজের সারি (snake_case কলাম) থেকে।
  factory CashBookEntry.fromMap(Map<String, dynamic> m) =>
      CashBookEntry(
        id: _s(m['id']),
        entryDate: _dt(m['entry_date']),
        type: CashBookEntryType.fromName(_s(m['type'], 'joma')),
        category: _s(m['category'], 'other'),
        amount: _i(m['amount']),
        note: _s(m['note']),
        isBankDeposit: _i(m['is_bank_deposit']) != 0,
        linkedSaleId: (m['linked_sale_id'] as String?)?.isEmpty == true
            ? null
            : m['linked_sale_id'] as String?,
        linkedReceiptId:
            (m['linked_receipt_id'] as String?)?.isEmpty == true
                ? null
                : m['linked_receipt_id'] as String?,
        createdAt: _dt(m['created_at']),
      );

  /// ডাটাবেজের সারিতে লেখার ম্যাপ (snake_case কলাম)।
  Map<String, dynamic> toMap() => {
        'id': id,
        'entry_date': entryDate.toIso8601String(),
        'type': type.name,
        'category': category,
        'amount': amount,
        'note': note,
        'is_bank_deposit': isBankDeposit ? 1 : 0,
        'linked_sale_id': linkedSaleId,
        'linked_receipt_id': linkedReceiptId,
        'created_at': createdAt.toIso8601String(),
      };

  /// ব্যাকআপ JSON (camelCase কী) থেকে।
  factory CashBookEntry.fromJson(Map<String, dynamic> j) =>
      CashBookEntry.fromMap({
        'id': j['id'],
        'entry_date': j['entryDate'],
        'type': j['type'],
        'category': j['category'],
        'amount': j['amount'],
        'note': j['note'],
        'is_bank_deposit': j['isBankDeposit'] == true ? 1 : 0,
        'linked_sale_id': j['linkedSaleId'],
        'linked_receipt_id': j['linkedReceiptId'],
        'created_at': j['createdAt'],
      });

  /// ব্যাকআপ JSON-এ লেখার ম্যাপ (camelCase কী)।
  Map<String, dynamic> toJson() => {
        'id': id,
        'entryDate': entryDate.toIso8601String(),
        'type': type.name,
        'category': category,
        'amount': amount,
        'note': note,
        'isBankDeposit': isBankDeposit,
        'linkedSaleId': linkedSaleId,
        'linkedReceiptId': linkedReceiptId,
        'createdAt': createdAt.toIso8601String(),
      };
}
