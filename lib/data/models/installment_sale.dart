// কিস্তিতে বিক্রি ও ফাইন্যান্স পার্টনারের সেটেলমেন্টের মডেল।
// নিয়ম: ডাউন পেমেন্ট দোকান সঙ্গে সঙ্গে পায়। বাকি টাকা
// (মোট দাম - ডাউন পেমেন্ট) পার্টনার পরে দোকানের ব্যাংক
// অ্যাকাউন্টে জমা দেয় — সেই জমার হিসাবই এখানে রাখা হয়।

enum SettlementStatus { pending, partial, received, overdue }

extension SettlementStatusX on SettlementStatus {
  String get labelBn => switch (this) {
        SettlementStatus.pending => 'জমা বাকি',
        SettlementStatus.partial => 'আংশিক জমা হয়েছে',
        SettlementStatus.received => 'পুরো জমা হয়েছে',
        SettlementStatus.overdue => 'সময় পেরিয়ে গেছে',
      };
  String get labelEn => switch (this) {
        SettlementStatus.pending => 'Pending',
        SettlementStatus.partial => 'Partial',
        SettlementStatus.received => 'Received',
        SettlementStatus.overdue => 'Overdue',
      };
}

/// পার্টনারের কাছ থেকে ব্যাংকে একবারে আসা টাকার রেকর্ড।
class SettlementReceipt {
  final String id;
  final double amount;
  final DateTime date;
  final String bankReference;
  final String note;

  const SettlementReceipt({
    required this.id,
    required this.amount,
    required this.date,
    this.bankReference = '',
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
        'bankReference': bankReference,
        'note': note,
      };

  factory SettlementReceipt.fromJson(Map<String, dynamic> j) =>
      SettlementReceipt(
        id: j['id'] as String,
        amount: (j['amount'] as num).toDouble(),
        date: DateTime.parse(j['date'] as String),
        bankReference: (j['bankReference'] ?? '') as String,
        note: (j['note'] ?? '') as String,
      );
}

/// ব্র্যান্ড শপ থেকে কিস্তিতে বিক্রি করা একটি মোবাইলের রেকর্ড।
class InstallmentSale {
  final String id;
  final String brandId;
  final String partnerId;

  /// partnerId == 'other' হলে ব্যবহারকারীর লেখা পার্টনারের নাম।
  final String customPartnerName;
  final String customerName;
  final String customerPhone;
  final String model;
  final String imei;
  final DateTime saleDate;

  /// মোবাইলের নগদ (ক্যাশ) দাম।
  final double cashPrice;

  /// কিস্তিতে বিক্রির মোট দাম। ক্যাশ দামের সমান হলে খালি রাখা যায়;
  /// 0 হলে cashPrice-ই ধরা হবে।
  final double emiPrice;

  /// দোকান সঙ্গে সঙ্গে পেয়েছে।
  final double downPayment;
  final String downPaymentMethod; // নগদ / বিকাশ / নগদ+বিকাশ ইত্যাদি

  final int tenureMonths;
  final String partnerApplicationId;

  /// চুক্তি অনুযায়ী পার্টনারের টাকা ব্যাংকে আসার কথা যে তারিখে।
  /// কোনো পার্টনারই প্রকাশ্যে এই সময় জানায়নি — তাই এটি
  /// নিজের চুক্তি দেখে বসাতে হবে। না জানা থাকলে null।
  final DateTime? expectedSettlementDate;

  final List<SettlementReceipt> receipts;
  final String note;

  const InstallmentSale({
    required this.id,
    required this.brandId,
    required this.partnerId,
    this.customPartnerName = '',
    required this.customerName,
    this.customerPhone = '',
    required this.model,
    this.imei = '',
    required this.saleDate,
    required this.cashPrice,
    this.emiPrice = 0,
    required this.downPayment,
    this.downPaymentMethod = 'নগদ',
    this.tenureMonths = 6,
    this.partnerApplicationId = '',
    this.expectedSettlementDate,
    this.receipts = const [],
    this.note = '',
  });

  double get totalPrice => emiPrice > 0 ? emiPrice : cashPrice;

  /// পার্টনারের কাছ থেকে দোকানের পাওনা = মোট দাম - ডাউন পেমেন্ট।
  double get partnerDue => (totalPrice - downPayment).clamp(0, 1e12);

  double get partnerReceived =>
      receipts.fold(0.0, (s, r) => s + r.amount);

  double get partnerOutstanding =>
      (partnerDue - partnerReceived).clamp(0, 1e12);

  bool get isSettled => partnerDue == 0 || partnerOutstanding <= 0;

  double get downPaymentPercent =>
      totalPrice == 0 ? 0 : (downPayment / totalPrice * 100);

  /// ফাইন্যান্স কোম্পানির সঙ্গে চুক্তির মেয়াদ (মাস) — শুধু
  /// চুক্তির তথ্য হিসেবে রাখা। ক্রেতার কিস্তি আদায় করা
  /// ফাইন্যান্স কোম্পানির দায়িত্ব; এই অ্যাপ ক্রেতার কিস্তি
  /// আদায় ট্র্যাক করে না। অ্যাপ শুধু ট্র্যাক করে দোকান যা
  /// পায়: সঙ্গে সঙ্গে পাওয়া ডাউন পেমেন্ট, আর কোম্পানির
  /// কাছ থেকে ব্যাংকে আসা টাকা।

  /// বিক্রির পর থেকে আজ পর্যন্ত কত দিন পার্টনারের টাকা বাকি।
  int daysSinceSale([DateTime? now]) =>
      (now ?? DateTime.now()).difference(saleDate).inDays;

  /// পুরো টাকা আসতে মোট কত দিন লেগেছে (শেষ রিসিট অনুযায়ী)।
  int? get settlementDays {
    if (!isSettled || receipts.isEmpty) return null;
    final last = receipts
        .map((r) => r.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    return last.difference(saleDate).inDays;
  }

  bool isOverdue([DateTime? now]) {
    if (isSettled) return false;
    final exp = expectedSettlementDate;
    if (exp == null) return false;
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final expDay = DateTime(exp.year, exp.month, exp.day);
    return today.isAfter(expDay);
  }

  SettlementStatus status([DateTime? now]) {
    if (isSettled) return SettlementStatus.received;
    if (isOverdue(now)) return SettlementStatus.overdue;
    if (partnerReceived > 0) return SettlementStatus.partial;
    return SettlementStatus.pending;
  }

  InstallmentSale copyWith({List<SettlementReceipt>? receipts}) =>
      InstallmentSale(
        id: id,
        brandId: brandId,
        partnerId: partnerId,
        customPartnerName: customPartnerName,
        customerName: customerName,
        customerPhone: customerPhone,
        model: model,
        imei: imei,
        saleDate: saleDate,
        cashPrice: cashPrice,
        emiPrice: emiPrice,
        downPayment: downPayment,
        downPaymentMethod: downPaymentMethod,
        tenureMonths: tenureMonths,
        partnerApplicationId: partnerApplicationId,
        expectedSettlementDate: expectedSettlementDate,
        receipts: receipts ?? this.receipts,
        note: note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brandId': brandId,
        'partnerId': partnerId,
        'customPartnerName': customPartnerName,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'model': model,
        'imei': imei,
        'saleDate': saleDate.toIso8601String(),
        'cashPrice': cashPrice,
        'emiPrice': emiPrice,
        'downPayment': downPayment,
        'downPaymentMethod': downPaymentMethod,
        'tenureMonths': tenureMonths,
        'partnerApplicationId': partnerApplicationId,
        'expectedSettlementDate': expectedSettlementDate?.toIso8601String(),
        'receipts': receipts.map((r) => r.toJson()).toList(),
        'note': note,
      };

  factory InstallmentSale.fromJson(Map<String, dynamic> j) =>
      InstallmentSale(
        id: j['id'] as String,
        brandId: j['brandId'] as String,
        partnerId: j['partnerId'] as String,
        customPartnerName: (j['customPartnerName'] ?? '') as String,
        customerName: (j['customerName'] ?? '') as String,
        customerPhone: (j['customerPhone'] ?? '') as String,
        model: (j['model'] ?? '') as String,
        imei: (j['imei'] ?? '') as String,
        saleDate: DateTime.parse(j['saleDate'] as String),
        cashPrice: (j['cashPrice'] as num).toDouble(),
        emiPrice: ((j['emiPrice'] ?? 0) as num).toDouble(),
        downPayment: (j['downPayment'] as num).toDouble(),
        downPaymentMethod: (j['downPaymentMethod'] ?? 'নগদ') as String,
        tenureMonths: (j['tenureMonths'] ?? 6) as int,
        partnerApplicationId: (j['partnerApplicationId'] ?? '') as String,
        expectedSettlementDate: j['expectedSettlementDate'] == null
            ? null
            : DateTime.parse(j['expectedSettlementDate'] as String),
        receipts: ((j['receipts'] ?? []) as List)
            .map((e) =>
                SettlementReceipt.fromJson(e as Map<String, dynamic>))
            .toList(),
        note: (j['note'] ?? '') as String,
      );
}
