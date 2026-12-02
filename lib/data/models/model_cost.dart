// মডেল অনুযায়ী ডিফল্ট ক্রয়মূল্য (P&L — লাভ-ক্ষতির হিসাব)।
//
// একটি (ব্র্যান্ড, মডেল) জোড়ার ডিফল্ট ক্রয়মূল্য — স্টকে নতুন
// মোবাইল তোলার সময় ক্রয়মূল্যের ঘরে আগে থেকে বসানোর
// (prefill) জন্য, UI worker ব্যবহার করবে।
//
// গুরুত্বপূর্ণ: এই ডিফল্ট মান কখনোই লাভের হিসাবে চুপচাপ
// বসানো হয় না — কোনো বিক্রির ক্রয়মূল্য না জানা থাকলে
// (বিক্রির costPrice-ও নেই, স্টক আইটেমের cost-ও ≤ ০)
// সেই বিক্রির লাভ UNKNOWN ধরা হয়, মোটে ধরা হয় না,
// শুধু unknownCount-এ গোনা হয়। দেখুন profit_calc.dart।
//
// fromJson সবসময় defensive: পুরোনো ব্যাকআপে না-থাকা কী
// থাকলে ডিফল্ট মান বসে, কখনো throw করে না।

String _s(dynamic v, [String d = '']) => v == null ? d : v.toString();

double _d(dynamic v, [double d = 0]) {
  if (v == null) return d;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? d;
}

DateTime _dt(dynamic v) {
  if (v == null) return DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? DateTime.now();
}

/// (ব্র্যান্ড, মডেল)-এর ডিফল্ট ক্রয়মূল্য।
/// ডাটাবেজে UNIQUE(brand_id, model) — এক জোড়ায় একটাই সারি।
class ModelCost {
  final String id;
  final String brandId;
  final String model;

  /// ডিফল্ট ক্রয়মূল্য (টাকা) — সবসময় ০-এর বেশি হতে হয়।
  final double defaultCost;
  final DateTime updatedAt;

  const ModelCost({
    required this.id,
    required this.brandId,
    this.model = '',
    required this.defaultCost,
    required this.updatedAt,
  });

  ModelCost copyWith({
    String? brandId,
    String? model,
    double? defaultCost,
    DateTime? updatedAt,
  }) =>
      ModelCost(
        id: id,
        brandId: brandId ?? this.brandId,
        model: model ?? this.model,
        defaultCost: defaultCost ?? this.defaultCost,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brandId': brandId,
        'model': model,
        'defaultCost': defaultCost,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ModelCost.fromJson(Map<String, dynamic> j) => ModelCost(
        id: _s(j['id']),
        brandId: _s(j['brandId']),
        model: _s(j['model']),
        defaultCost: _d(j['defaultCost']),
        updatedAt: _dt(j['updatedAt']),
      );
}
