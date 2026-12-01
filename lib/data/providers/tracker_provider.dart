import 'package:flutter/foundation.dart';

import '../backup/backup_service.dart';
import '../database/app_database.dart';
import '../dummy_data.dart';
import '../models/incentive.dart';
import '../models/installment_sale.dart';

/// অ্যাপের সব ডেটার একমাত্র উৎস। সবকিছু একটি SQLite ডাটাবেজে
/// (`firoza_tracker.db`) সেভ থাকে — অ্যাপ বন্ধ করলেও ডেটা থাকে।
/// প্রতিটি পরিবর্তন সঙ্গে সঙ্গে ডাটাবেজে লেখা হয়।
class TrackerProvider extends ChangeNotifier {
  TrackerProvider() {
    _init();
  }

  static const String appVersion = '1.2.0';

  List<BrandTarget> targets = initialTargets();
  List<IncentiveRule> incentives = List.of(initialIncentives);
  List<Claim> claims = List.of(initialClaims);
  List<InstallmentSale> installmentSales =
      List.of(initialInstallmentSales);

  bool isLoading = true;

  /// ডাটাবেজ খুলতে না পারলে (যেমন টেস্ট পরিবেশে) মেমরিতেই চলবে।
  bool databaseAvailable = false;

  Future<void> _init() async {
    try {
      final db = AppDatabase.instance;
      var dbTargets = await db.loadTargets();
      if (dbTargets.isEmpty) {
        // প্রথম চালু: ৮ ব্র্যান্ডের খালি টার্গেট কাঠামো বসিয়ে সেভ।
        for (final t in targets) {
          await db.saveTarget(t);
        }
        dbTargets = targets;
      }
      targets = _orderTargets(dbTargets);
      incentives = await db.loadIncentives();
      claims = await db.loadClaims();
      installmentSales = await db.loadSales();
      databaseAvailable = true;
    } catch (e) {
      debugPrint('Database unavailable, running in-memory: $e');
      databaseAvailable = false;
    }
    isLoading = false;
    notifyListeners();
  }

  List<BrandTarget> _orderTargets(List<BrandTarget> list) {
    final order = initialTargets().map((e) => e.brandId).toList();
    final sorted = [...list]..sort((a, b) =>
          order.indexOf(a.brandId).compareTo(order.indexOf(b.brandId)));
    // ডাটাবেজে কোনো ব্র্যান্ড বাদ থাকলে খালি কাঠামো যোগ হয়।
    for (final t in initialTargets()) {
      if (!sorted.any((e) => e.brandId == t.brandId)) sorted.add(t);
    }
    return sorted;
  }

  Future<void> _persist(Future<void> Function() action) async {
    if (!databaseAvailable) return;
    try {
      await action();
    } catch (e) {
      debugPrint('Database write failed: $e');
    }
  }

  // ---- রেকর্ড সংখ্যা (সেটিংস / ব্যাকআপ স্ক্রিনের জন্য) ----
  int get receiptCount =>
      installmentSales.fold(0, (s, e) => s + e.receipts.length);
  int get totalRecordCount =>
      targets.length + incentives.length + claims.length +
      installmentSales.length + receiptCount;

  // ---- টার্গেট ও ইনসেনটিভ ----
  double get totalTargetAmount =>
      targets.fold(0, (s, t) => s + t.targetAmount);
  double get totalAchievedAmount =>
      targets.fold(0, (s, t) => s + t.achievedAmount);
  int get totalTargetQty => targets.fold(0, (s, t) => s + t.targetQty);
  int get totalAchievedQty =>
      targets.fold(0, (s, t) => s + t.achievedQty);
  double get totalIncentiveEarned => claims
      .where((c) => c.status != ClaimStatus.pending)
      .fold(0, (s, c) => s + c.amount);
  int get pendingClaims =>
      claims.where((c) => c.status == ClaimStatus.pending).length;

  void updateTarget(String brandId, BrandTarget t) {
    final i = targets.indexWhere((e) => e.brandId == brandId);
    if (i >= 0) {
      targets[i] = t;
      notifyListeners();
      _persist(() => AppDatabase.instance.saveTarget(t));
    }
  }

  void addIncentive(IncentiveRule r) {
    incentives.add(r);
    notifyListeners();
    _persist(() => AppDatabase.instance.saveIncentive(r));
  }

  void removeIncentive(String id) {
    incentives.removeWhere((e) => e.id == id);
    notifyListeners();
    _persist(() => AppDatabase.instance.deleteIncentive(id));
  }

  void addClaim(Claim c) {
    claims.add(c);
    notifyListeners();
    _persist(() => AppDatabase.instance.saveClaim(c));
  }

  void setClaimStatus(String id, ClaimStatus s) {
    final i = claims.indexWhere((e) => e.id == id);
    if (i >= 0) {
      claims[i] = claims[i].copyWith(status: s);
      notifyListeners();
      _persist(() => AppDatabase.instance.saveClaim(claims[i]));
    }
  }

  // ---- কিস্তিতে বিক্রি ও পার্টনার সেটেলমেন্ট ----
  int get totalInstallmentSalesCount => installmentSales.length;

  /// সব কিস্তি-বিক্রিতে দোকান সঙ্গে সঙ্গে পাওয়া ডাউন পেমেন্টের মোট।
  double get totalDownPaymentReceived =>
      installmentSales.fold(0, (s, e) => s + e.downPayment);

  /// পার্টনারদের কাছ থেকে মোট পাওনা (ডাউন পেমেন্ট বাদে)।
  double get totalPartnerDue =>
      installmentSales.fold(0, (s, e) => s + e.partnerDue);

  /// পার্টনাররা ব্যাংকে মোট যত জমা দিয়েছে।
  double get totalPartnerReceived =>
      installmentSales.fold(0, (s, e) => s + e.partnerReceived);

  /// এখনো ব্যাংকে আসা বাকি মোট টাকা।
  double get totalPartnerOutstanding =>
      installmentSales.fold(0, (s, e) => s + e.partnerOutstanding);

  int get pendingSettlementCount =>
      installmentSales.where((e) => !e.isSettled).length;

  int get overdueSettlementCount =>
      installmentSales.where((e) => e.isOverdue()).length;

  List<InstallmentSale> salesForBrand(String brandId) =>
      installmentSales.where((e) => e.brandId == brandId).toList();

  double outstandingForPartner(String partnerId) => installmentSales
      .where((e) => e.partnerId == partnerId)
      .fold(0, (s, e) => s + e.partnerOutstanding);

  /// কোম্পানি অনুযায়ী মোট পাওনা (receivable) — ওই কোম্পানির
  /// সব বিক্রিতে ব্যাংকে আসার কথা ছিল মোট কত।
  double receivableForPartner(String partnerId) => installmentSales
      .where((e) => e.partnerId == partnerId)
      .fold(0, (s, e) => s + e.partnerDue);

  /// কোম্পানি অনুযায়ী ব্যাংকে প্রকৃত প্রাপ্ত মোট।
  double receivedForPartner(String partnerId) => installmentSales
      .where((e) => e.partnerId == partnerId)
      .fold(0, (s, e) => s + e.partnerReceived);

  /// কোম্পানি অনুযায়ী ডাউন পেমেন্টের মোট — এটি আলাদা হিসাব:
  /// ডাউন পেমেন্ট ক্রেতা দোকানকে সঙ্গে সঙ্গে দেয়, কোম্পানির
  /// ব্যাংক জমার সঙ্গে এটি মেশানো হয় না।
  double downPaymentForPartner(String partnerId) => installmentSales
      .where((e) => e.partnerId == partnerId)
      .fold(0, (s, e) => s + e.downPayment);

  /// যেসব কোম্পানির বিক্রি আছে, তাদের id-র তালিকা।
  List<String> get partnerIdsWithSales =>
      installmentSales.map((e) => e.partnerId).toSet().toList();

  double outstandingForBrand(String brandId) => salesForBrand(brandId)
      .fold(0, (s, e) => s + e.partnerOutstanding);

  void addInstallmentSale(InstallmentSale sale) {
    installmentSales.insert(0, sale);
    notifyListeners();
    _persist(() => AppDatabase.instance.saveSale(sale));
  }

  void removeInstallmentSale(String id) {
    installmentSales.removeWhere((e) => e.id == id);
    notifyListeners();
    _persist(() => AppDatabase.instance.deleteSale(id));
  }

  /// পার্টনারের টাকা ব্যাংকে এলে এই রিসিট যোগ হয়।
  void recordSettlementReceipt(String saleId, SettlementReceipt receipt) {
    final i = installmentSales.indexWhere((e) => e.id == saleId);
    if (i < 0) return;
    final sale = installmentSales[i];
    installmentSales[i] =
        sale.copyWith(receipts: [...sale.receipts, receipt]);
    notifyListeners();
    _persist(() => AppDatabase.instance.saveSale(installmentSales[i]));
  }

  void removeSettlementReceipt(String saleId, String receiptId) {
    final i = installmentSales.indexWhere((e) => e.id == saleId);
    if (i < 0) return;
    final sale = installmentSales[i];
    installmentSales[i] = sale.copyWith(
        receipts:
            sale.receipts.where((r) => r.id != receiptId).toList());
    notifyListeners();
    _persist(() => AppDatabase.instance.saveSale(installmentSales[i]));
  }

  // ---- ব্যাকআপ / রিস্টোর ----

  /// বর্তমান সব ডেটা ব্যাকআপ-ফরম্যাটে সাজায়।
  Map<String, dynamic> backupData() => {
        'targets': targets.map((e) => e.toJson()).toList(),
        'incentives': incentives.map((e) => e.toJson()).toList(),
        'claims': claims.map((e) => e.toJson()).toList(),
        'installmentSales':
            installmentSales.map((e) => e.toJson()).toList(),
      };

  /// যাচাই করা ব্যাকআপ JSON থেকে সব ডেটা রিস্টোর করে —
  /// আগের ডেটা পুরোপুরি বদলে যায়, ডাটাবেজেও সেভ হয়।
  Future<void> restoreFromBackup(Map<String, dynamic> backupJson) async {
    final error = BackupService.validateBackup(backupJson);
    if (error != null) throw FormatException(error);
    final data = backupJson['data'] as Map<String, dynamic>;
    List<T> parse<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((data[key] ?? []) as List)
            .map((e) => f(e as Map<String, dynamic>))
            .toList();

    final newTargets = _orderTargets(parse('targets', BrandTarget.fromJson));
    final newIncentives = parse('incentives', IncentiveRule.fromJson);
    final newClaims = parse('claims', Claim.fromJson);
    final newSales =
        parse('installmentSales', InstallmentSale.fromJson);

    targets = newTargets;
    incentives = newIncentives;
    claims = newClaims;
    installmentSales = newSales;
    notifyListeners();

    if (databaseAvailable) {
      await AppDatabase.instance.importAll(
        targets: newTargets,
        incentives: newIncentives,
        claims: newClaims,
        sales: newSales,
      );
    }
  }

  /// Excel-এ খোলার মতো CSV — সব কিস্তি-বিক্রি ও সেটেলমেন্টের অবস্থা।
  String installmentCsv() {
    String esc(String v) => '"${v.replaceAll('"', '""')}"';
    final rows = <String>[
      'Sale Date,Brand,Partner,Customer,Phone,Model,IMEI,'
          'Total Price,Down Payment,Receivable From Company,'
          'Received From Company,Still Pending,Status,'
          'Expected Settlement,Date Received,Bank Reference,'
          'Days Outstanding,Application ID',
    ];
    for (final s in installmentSales) {
      final lastRef =
          s.receipts.isEmpty ? '' : s.receipts.last.bankReference;
      final lastDate = s.receipts.isEmpty
          ? ''
          : s.receipts.last.date.toIso8601String().substring(0, 10);
      rows.add([
        s.saleDate.toIso8601String().substring(0, 10),
        s.brandId,
        s.partnerId == 'other' ? s.customPartnerName : s.partnerId,
        esc(s.customerName),
        s.customerPhone,
        esc(s.model),
        s.imei,
        s.totalPrice.toStringAsFixed(0),
        s.downPayment.toStringAsFixed(0),
        s.partnerDue.toStringAsFixed(0),
        s.partnerReceived.toStringAsFixed(0),
        s.partnerOutstanding.toStringAsFixed(0),
        s.status().labelEn,
        s.expectedSettlementDate
                ?.toIso8601String()
                .substring(0, 10) ??
            '',
        lastDate,
        esc(lastRef),
        s.isSettled ? '0' : s.daysSinceSale().toString(),
        esc(s.partnerApplicationId),
      ].join(','));
    }
    return rows.join('\n');
  }
}
