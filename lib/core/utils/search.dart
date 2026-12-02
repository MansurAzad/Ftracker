import '../../data/models/incentive.dart';
import '../../data/models/installment_sale.dart';

/// খোঁজার জন্য বিশুদ্ধ (pure) সাহায্যকারী ফাংশন।
/// কোনো প্রোভাইডার ইমপোর্ট নেই — শুধু মডেল।
/// সব মিল খালি খোঁজা (empty query) হলে true দেয়,
/// বড়-ছোট হাতের অক্ষর ধরে না, আর খোঁজার শব্দের
/// আগের-পরের ফাঁকা জায়গা উপেক্ষা করে।

String _norm(String query) => query.trim().toLowerCase();

bool _contains(String value, String query) =>
    value.toLowerCase().contains(query);

/// মোবাইল নম্বর মেলানোর জন্য ফাঁকা জায়গা ও ড্যাশ বাদ দেওয়া।
String _digitsOnly(String value) =>
    value.replaceAll(RegExp(r'[\s\-()]'), '');

/// কিস্তি-বিক্রি: IMEI, ক্রেতার নাম, মোবাইল নম্বর, মডেল,
/// পার্টনার অ্যাপ্লিকেশন আইডি বা ব্র্যান্ড আইডি দিয়ে মেলে।
bool matchesSaleQuery(InstallmentSale sale, String query) {
  final q = _norm(query);
  if (q.isEmpty) return true;
  final phone = _digitsOnly(sale.customerPhone).toLowerCase();
  final qPhone = _digitsOnly(q);
  return _contains(sale.imei, q) ||
      _contains(sale.customerName, q) ||
      phone.contains(qPhone) ||
      _contains(sale.model, q) ||
      _contains(sale.partnerApplicationId, q) ||
      _contains(sale.brandId, q);
}

/// ক্লেইম: শিরোনাম, ব্র্যান্ড আইডি, রেফারেন্স নম্বর বা
/// অবস্থার বাংলা লেবেল দিয়ে মেলে।
bool matchesClaimQuery(Claim claim, String query) {
  final q = _norm(query);
  if (q.isEmpty) return true;
  return _contains(claim.title, q) ||
      _contains(claim.brandId, q) ||
      _contains(claim.referenceNo, q) ||
      _contains(claim.status.labelBn, q) ||
      _contains(claim.status.name, q);
}

/// ইনসেনটিভ নিয়ম: শিরোনাম, ব্র্যান্ড আইডি বা ধরনের
/// বাংলা/ইংরেজি লেবেল দিয়ে মেলে।
bool matchesIncentiveQuery(IncentiveRule rule, String query) {
  final q = _norm(query);
  if (q.isEmpty) return true;
  return _contains(rule.title, q) ||
      _contains(rule.brandId, q) ||
      _contains(rule.type.labelBn, q) ||
      _contains(rule.type.labelEn, q) ||
      _contains(rule.type.name, q);
}

/// ক্রেতা: নাম বা মোবাইল নম্বর দিয়ে মেলে।
bool matchesCustomerQuery(String name, String phone, String query) {
  final q = _norm(query);
  if (q.isEmpty) return true;
  final phoneNorm = _digitsOnly(phone).toLowerCase();
  final qPhone = _digitsOnly(q);
  return _contains(name, q) || phoneNorm.contains(qPhone);
}
