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
  factory BrandTarget.fromJson(Map<String, dynamic> j) => BrandTarget(brandId: j['brandId'] as String, targetQty: (j['targetQty'] ?? 0) as int, achievedQty: (j['achievedQty'] ?? 0) as int, targetAmount: ((j['targetAmount'] ?? 0) as num).toDouble(), achievedAmount: ((j['achievedAmount'] ?? 0) as num).toDouble(), month: (j['month'] ?? '') as String);
}
class IncentiveRule {
  final String id, brandId, title, policyNote; final IncentiveType type; final double amountPerUnit; final String period;
  const IncentiveRule({required this.id, required this.brandId, required this.title, required this.type, this.amountPerUnit=0, this.period='', this.policyNote=''});
  Map<String, dynamic> toJson() => {'id': id, 'brandId': brandId, 'title': title, 'type': type.name, 'amountPerUnit': amountPerUnit, 'period': period, 'policyNote': policyNote};
  factory IncentiveRule.fromJson(Map<String, dynamic> j) => IncentiveRule(id: j['id'] as String, brandId: j['brandId'] as String, title: (j['title'] ?? '') as String, type: IncentiveType.values.firstWhere((e) => e.name == j['type'], orElse: () => IncentiveType.retailer), amountPerUnit: ((j['amountPerUnit'] ?? 0) as num).toDouble(), period: (j['period'] ?? '') as String, policyNote: (j['policyNote'] ?? '') as String);
}
class Claim {
  final String id, brandId, title; final double amount; final ClaimStatus status; final DateTime date;
  const Claim({required this.id, required this.brandId, required this.title, required this.amount, required this.status, required this.date});
  Claim copyWith({ClaimStatus? status}) => Claim(id:id,brandId:brandId,title:title,amount:amount,status:status??this.status,date:date);
  Map<String, dynamic> toJson() => {'id': id, 'brandId': brandId, 'title': title, 'amount': amount, 'status': status.name, 'date': date.toIso8601String()};
  factory Claim.fromJson(Map<String, dynamic> j) => Claim(id: j['id'] as String, brandId: j['brandId'] as String, title: (j['title'] ?? '') as String, amount: ((j['amount'] ?? 0) as num).toDouble(), status: ClaimStatus.values.firstWhere((e) => e.name == j['status'], orElse: () => ClaimStatus.pending), date: DateTime.parse(j['date'] as String));
}
