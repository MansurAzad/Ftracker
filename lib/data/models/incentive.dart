enum IncentiveType { retailer, brandShop, dealer }
extension IncentiveTypeX on IncentiveType {
  String get labelBn => switch(this){ IncentiveType.retailer=>'রিটেইলার', IncentiveType.brandShop=>'ব্র্যান্ড শপ', IncentiveType.dealer=>'ডিলার হাউস' };
  String get labelEn => switch(this){ IncentiveType.retailer=>'Retailer', IncentiveType.brandShop=>'Brand Shop', IncentiveType.dealer=>'Dealer House' };
}
enum ClaimStatus { pending, approved, paid }
extension ClaimStatusX on ClaimStatus { String get labelBn => switch(this){ ClaimStatus.pending=>'অপেক্ষমাণ', ClaimStatus.approved=>'অনুমোদিত', ClaimStatus.paid=>'পরিশোধিত' }; }

class BrandTarget {
  final String brandId; final int targetQty; final int achievedQty; final double targetAmount; final double achievedAmount; final String month;
  const BrandTarget({required this.brandId, this.targetQty=0, this.achievedQty=0, this.targetAmount=0, this.achievedAmount=0, this.month=''});
  double get progress => targetQty==0?0:(achievedQty/targetQty).clamp(0,1);
  int get remainingQty => (targetQty-achievedQty).clamp(0, 999999999);
  BrandTarget copyWith({int? targetQty,int? achievedQty,double? targetAmount,double? achievedAmount,String? month}) => BrandTarget(brandId:brandId,targetQty:targetQty??this.targetQty,achievedQty:achievedQty??this.achievedQty,targetAmount:targetAmount??this.targetAmount,achievedAmount:achievedAmount??this.achievedAmount,month:month??this.month);
  Map<String, dynamic> toJson() => {'brandId': brandId, 'targetQty': targetQty, 'achievedQty': achievedQty, 'targetAmount': targetAmount, 'achievedAmount': achievedAmount, 'month': month};
  /// month না থাকলে / খালি থাকলে / পুরোনো 'চলতি মাস' লেখা থাকলে
  /// '' হয় — কলার (provider) তখন নির্বাচিত মাস বসায়। কখনো
  /// 'চলতি মাস' ডিফল্ট হিসেবে ফেরত দেওয়া হয় না।
  factory BrandTarget.fromJson(Map<String, dynamic> j) {
    final raw = j['month'];
    final m = raw == null ? '' : raw.toString();
    return BrandTarget(
      brandId: (j['brandId'] ?? '') as String,
      targetQty: ((j['targetQty'] ?? 0) as num).toInt(),
      achievedQty: ((j['achievedQty'] ?? 0) as num).toInt(),
      targetAmount: ((j['targetAmount'] ?? 0) as num).toDouble(),
      achievedAmount: ((j['achievedAmount'] ?? 0) as num).toDouble(),
      month: (m.isEmpty || m == 'চলতি মাস') ? '' : m,
    );
  }
}
class IncentiveRule {
  final String id, brandId, title, policyNote; final IncentiveType type; final double amountPerUnit; final String period;
  /// নিয়মের সাপোর্টিং ডকুমেন্টের পথ (যেমন ছবি/PDF) — না থাকলে ''।
  final String documentPath;
  const IncentiveRule({required this.id, required this.brandId, required this.title, required this.type, this.amountPerUnit=0, this.period='', this.policyNote='', this.documentPath=''});
  /// একটি নিয়মে [qty] পিস অর্জনে মোট অর্জিত ইনসেনটিভ।
  double earnedForQty(int qty) => amountPerUnit * qty;
  Map<String, dynamic> toJson() => {'id': id, 'brandId': brandId, 'title': title, 'type': type.name, 'amountPerUnit': amountPerUnit, 'period': period, 'policyNote': policyNote, 'documentPath': documentPath};
  factory IncentiveRule.fromJson(Map<String, dynamic> j) => IncentiveRule(id: j['id'] as String, brandId: j['brandId'] as String, title: (j['title'] ?? '') as String, type: IncentiveType.values.firstWhere((e) => e.name == j['type'], orElse: () => IncentiveType.retailer), amountPerUnit: ((j['amountPerUnit'] ?? 0) as num).toDouble(), period: (j['period'] ?? '') as String, policyNote: (j['policyNote'] ?? '') as String, documentPath: (j['documentPath'] ?? '') as String);
}
class Claim {
  final String id, brandId, title; final double amount; final ClaimStatus status; final DateTime date;
  /// ক্লেইমের রেফারেন্স নম্বর, যেমন 'FZ-AB12CD34'। পুরোনো (v1)
  /// ব্যাকআপে না থাকলে '' হয়; নতুন ক্লেইমে provider তৈরি করে দেয়।
  final String referenceNo;
  /// ক্লেইমের সাপোর্টিং ডকুমেন্টের পথ (যেমন ছবি/PDF) — না থাকলে ''।
  final String documentPath;
  const Claim({required this.id, required this.brandId, required this.title, required this.amount, required this.status, required this.date, this.referenceNo='', this.documentPath=''});
  Claim copyWith({ClaimStatus? status, String? referenceNo, String? title, double? amount, DateTime? date, String? brandId, String? documentPath}) => Claim(id:id,brandId:brandId??this.brandId,title:title??this.title,amount:amount??this.amount,status:status??this.status,date:date??this.date,referenceNo:referenceNo??this.referenceNo,documentPath:documentPath??this.documentPath);
  Map<String, dynamic> toJson() => {'id': id, 'brandId': brandId, 'title': title, 'amount': amount, 'status': status.name, 'date': date.toIso8601String(), 'referenceNo': referenceNo, 'documentPath': documentPath};
  factory Claim.fromJson(Map<String, dynamic> j) => Claim(
        id: j['id'] as String,
        brandId: (j['brandId'] ?? '') as String,
        title: (j['title'] ?? '') as String,
        amount: ((j['amount'] ?? 0) as num).toDouble(),
        status: ClaimStatus.values.firstWhere((e) => e.name == j['status'], orElse: () => ClaimStatus.pending),
        date: j['date'] == null ? DateTime.now() : (DateTime.tryParse(j['date'].toString()) ?? DateTime.now()),
        referenceNo: (j['referenceNo'] ?? '') as String,
        documentPath: (j['documentPath'] ?? '') as String,
      );
}
