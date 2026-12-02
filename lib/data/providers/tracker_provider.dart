import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'dart:math';
import '../../core/utils/ids.dart';
import '../backup/backup_service.dart';
import '../database/app_database.dart';
import '../dummy_data.dart';
import '../models/app_user.dart';
import '../models/bank_account.dart';
import '../models/cash_book_entry.dart';
import '../models/directory.dart';
import '../models/incentive.dart';
import '../models/installment_sale.dart';
import '../models/model_cost.dart';
import '../models/policy.dart';
import '../models/stock.dart';
import '../models/sync_conflict.dart';
import '../profit/profit_calc.dart' as profit_calc;

/// অ্যাপের সব ডেটার একমাত্র উৎস। সবকিছু একটি SQLite ডাটাবেজে
/// (`firoza_tracker.db`, স্কিমা v5) সেভ থাকে — অ্যাপ বন্ধ করলেও
/// ডেটা থাকে। প্রতিটি পরিবর্তন সঙ্গে সঙ্গে ডাটাবেজে লেখা হয়।
///
/// আচরণ-পরিবর্তন (v1.2.0+3 → 1.3.0):
/// - ডাটাবেজ খোলা না গেলে (databaseAvailable == false) কোনো
///   add/update/remove মেথড মেমরির তালিকাও বদলায় না — আগে
///   মেমরিতে যোগ হয়ে ডাটাবেজে লেখা চুপচাপ ব্যর্থ হতো। এখন
///   lastDatabaseError-এ 'ডাটাবেজ খোলা যায়নি — ডেটা সেভ হবে না'
///   বসে, UI-তে ব্যানার দেখায়, এবং মেথডটি কিছু না করে ফেরে।
/// - ডাটাবেজে লেখা ব্যর্থ হলে _persist আর চুপচাপ debugPrint
///   করে না — lastDatabaseError বসিয়ে error আবার throw করে,
///   যাতে কলার/UI দেখাতে পারে। তাই পরিবর্তনকারী মেথডগুলো
///   এখন Future<void> — কলারকে await করে try/catch করতে হবে।
/// - totalTargetQty/Amount ও totalAchievedQty/Amount এখন
///   শুধু নির্বাচিত মাসের (selectedMonth) টার্গেট ধরে — আগে
///   সব মাসের সারি যোগ হতো।
/// - totalIncentiveEarned এখন নির্বাচিত মাসের হিসাব-করা
///   (computed) অর্জিত ইনসেনটিভ — ক্লেইমের যোগফল নয়। পুরোনো
///   ক্লেইম-যোগফলের হিসাব totalClaimedAmount-এ আছে।
class TrackerProvider extends ChangeNotifier {
  TrackerProvider() {
    _init();
  }

  static const String appVersion = '1.6.0';

  /// মার্জ-সময়ের আইডি তৈরিকারক। foundation স্ট্রিমের
  /// আইডি-সহায়ক ফাইলটি এই মার্জে আসেনি (ওই স্ট্রিমের
  /// ফলাফল সরানো হয়েছে), তাই ইনলাইন পদ্ধতি ব্যবহার করা হলো।
  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(999999)}';

  /// মাসের ফরম্যাট 'yyyy-MM', যেমন '2026-12'।
  static String currentMonth() =>
      DateFormat('yyyy-MM').format(DateTime.now());

  /// 'yyyy-MM' মাসে [delta] মাস যোগ/বিয়োগ করে।
  static String addMonths(String month, int delta) {
    final parts = month.split('-');
    final y = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 0;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 1;
    final d = DateTime(y, m + delta, 1);
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}';
  }

  static const _bnMonths = <String>[
    'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
    'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
  ];

  static String _bnDigits(String s) {
    const en = '0123456789';
    const bn = '০১২৩৪৫৬৭৮৯';
    var out = s;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(en[i], bn[i]);
    }
    return out;
  }

  /// '2026-12' → 'ডিসেম্বর ২০২৬' (ভুল ফরম্যাট হলে যেমন আছে তেমন)।
  static String monthLabel(String month) {
    final parts = month.split('-');
    if (parts.length != 2) return month;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return month;
    return '${_bnMonths[m - 1]} ${_bnDigits(y.toString())}';
  }

  List<BrandTarget> targets = initialTargets();
  List<IncentiveRule> incentives = List.of(initialIncentives);
  List<Claim> claims = List.of(initialClaims);
  List<InstallmentSale> installmentSales =
      List.of(initialInstallmentSales);
  List<StockItem> stockItems = [];
  List<SaleRecord> salesRecords = [];
  List<Customer> customers = [];
  List<Shop> shops = [];
  List<StaffMember> staff = [];
  List<Retailer> retailers = [];
  List<Policy> policies = [];

  /// ক্যাশ বইয়ের লাইন (জমা/খরচ) — নতুন আগে
  /// (entry_date DESC, created_at DESC)।
  List<CashBookEntry> cashBookEntries = [];

  /// (ব্র্যান্ড, মডেল)-এর ডিফল্ট ক্রয়মূল্য — স্টকে তোলার
  /// সময় prefill-এর জন্য। লাভের হিসাবে এটি চুপচাপ বসে না
  /// (profit_calc.dart দেখুন)।
  List<ModelCost> modelCosts = [];

  /// দোকানের ব্যাংক অ্যাকাউন্ট — ওপেনিং ব্যালেন্সসহ।
  List<BankAccount> bankAccounts = [];

  /// অডিট লগ — নতুন সারি আগে (created_at DESC)।
  List<AuditLogEntry> auditLog = [];

  /// পার্টনার প্রতি SLA সেটিং — partnerId দিয়ে চেনা হয়।
  Map<String, PartnerSetting> partnerSettings = {};

  /// অ্যাপে তৈরি ব্যাকআপগুলোর মেটাডেটা (নতুন আগে)।
  List<BackupRecord> backupRecords = [];

  /// বর্তমানে দেখানো মাস ('yyyy-MM') — ড্যাশবোর্ড, টার্গেট ও
  /// রিপোর্ট — সবাই এই একটাই মাস ব্যবহার করে।
  String selectedMonth = currentMonth();

  bool isLoading = true;

  /// ডাটাবেজ খুলতে না পারলে (যেমন টেস্ট পরিবেশে) মেমরিতেই চলবে।
  bool databaseAvailable = false;

  /// শেষ ডাটাবেজ ত্রুটির বার্তা (সফল হলে null)। UI ব্যানারে দেখায়।
  String? lastDatabaseError;

  bool get hasDatabaseError => lastDatabaseError != null;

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
      stockItems = await db.loadStockItems();
      salesRecords = await db.loadSaleRecords();
      customers = await db.loadCustomers();
      shops = await db.loadShops();
      staff = await db.loadStaff();
      retailers = await db.loadRetailers();
      policies = await db.loadPolicies();
      cashBookEntries = await db.loadCashBookEntries();
      bankAccounts = await db.loadBankAccounts();
      modelCosts = await db.loadModelCosts();
      auditLog = await db.loadAuditLog();
      partnerSettings = {
        for (final s in await db.loadPartnerSettings())
          s.partnerId: s,
      };
      backupRecords = await db.loadBackupRecords();
      databaseAvailable = true;
      lastDatabaseError = null;
      // চলতি মাসে কোনো ব্র্যান্ডের সারি না থাকলে খালি সারি বানানো।
      _ensureTargetsForMonth(selectedMonth);
    } catch (e) {
      debugPrint('Database unavailable, running in-memory: $e');
      databaseAvailable = false;
      lastDatabaseError = 'ডাটাবেজ খোলা যায়নি — ডেটা সেভ হবে না';
    }
    isLoading = false;
    notifyListeners();
  }

  List<BrandTarget> _orderTargets(List<BrandTarget> list) {
    final order = initialTargets().map((e) => e.brandId).toList();
    final sorted = [...list]..sort((a, b) {
          final byBrand =
              order.indexOf(a.brandId).compareTo(order.indexOf(b.brandId));
          if (byBrand != 0) return byBrand;
          return a.month.compareTo(b.month);
        });
    return sorted;
  }

  /// ডাটাবেজে লেখে; ব্যর্থ হলে lastDatabaseError বসিয়ে
  /// error আবার throw করে (চুপচাপ গিলে ফেলা হয় না)।
  Future<void> _persist(Future<void> Function() action) async {
    if (!databaseAvailable) return;
    try {
      await action();
    } catch (e) {
      lastDatabaseError = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// সেভের আগে ডাটাবেজ আছে কি না যাচাই। না থাকলে
  /// lastDatabaseError বসিয়ে false ফেরত দেয়; কলার তখন
  /// মেমরির তালিকাও বদলাবে না। (আবার খোলার চেষ্টা করে না।)
  Future<bool> ensureDatabaseAvailable() async {
    if (databaseAvailable) return true;
    lastDatabaseError = 'ডাটাবেজ খোলা যায়নি — ডেটা সেভ হবে না';
    notifyListeners();
    return false;
  }

  /// বর্তমান ব্যবহারকারীর নাম — অডিট লগে actor হিসেবে বসে।
  /// অ্যাপ LockProvider.currentUser থেকে এটি বসায় (যেমন
  /// main.dart/app.dart-এ); না বসানো থাকলে 'অ্যাডমিন' ধরা হয়।
  String? currentActor;

  /// অডিট লগে একটি সারি যোগ করে — তৈরি/বদল/মোছার হিসাব।
  /// best-effort: লগ লেখা ব্যর্থ হলে মূল লেখা আটকায় না —
  /// error এখানেই ধরা হয়, কখনো throw করে না। মূল লেখা
  /// সফল হওয়ার পরেই ডাকতে হবে (ব্যর্থ লেখার লগ হয় না)।
  /// action: 'create' / 'update' / 'delete'।
  /// actor: যে ব্যবহারকারী কাজটি করল — না দিলে currentActor,
  /// সেটিও না থাকলে 'অ্যাডমিন'।
  Future<void> logAction(String entityType, String entityId,
      String action, String detail,
      {String? actor}) async {
    final entry = AuditLogEntry(
      id: newId(),
      entityType: entityType,
      entityId: entityId,
      action: action,
      actor: actor ?? currentActor ?? 'অ্যাডমিন',
      detail: detail,
      createdAt: DateTime.now(),
    );
    auditLog.insert(0, entry);
    notifyListeners();
    if (!databaseAvailable) return;
    try {
      await AppDatabase.instance.saveAuditLog(entry);
    } catch (_) {
      // লগ ব্যর্থ হলেও মূল কাজ আটকাবে না; মেমরির সারিটি থাকে।
    }
  }

  /// [month]-এ কোনো ব্র্যান্ডের টার্গেট সারি না থাকলে খালি
  /// সারি (টার্গেট ০, অর্জন ০) মেমরিতে যোগ করে ডাটাবেজে সেভ
  /// করে। লেখা ব্যর্থ হলে _persist-ই lastDatabaseError বসায়;
  /// এখানে সেই error ধরা হয় যাতে মাস বদলানো আটকে না যায়।
  void _ensureTargetsForMonth(String month) {
    final missing = <BrandTarget>[];
    for (final t in initialTargets()) {
      if (!targets.any(
          (e) => e.brandId == t.brandId && e.month == month)) {
        final row = BrandTarget(brandId: t.brandId, month: month);
        targets.add(row);
        missing.add(row);
      }
    }
    if (missing.isEmpty) return;
    targets = _orderTargets(targets);
    for (final row in missing) {
      _persist(() => AppDatabase.instance.saveTarget(row))
          .then((_) {}, onError: (_) {});
    }
  }

  // ---- রেকর্ড সংখ্যা (সেটিংস / ব্যাকআপ স্ক্রিনের জন্য) ----
  int get receiptCount =>
      installmentSales.fold(0, (s, e) => s + e.receipts.length);
  int get totalRecordCount =>
      targets.length +
      incentives.length +
      claims.length +
      installmentSales.length +
      receiptCount +
      stockItems.length +
      salesRecords.length +
      customers.length +
      shops.length +
      staff.length +
      retailers.length +
      policies.length +
      cashBookEntries.length +
      bankAccounts.length +
      modelCosts.length +
      partnerSettings.length +
      auditLog.length;

  // ---- মাসভিত্তিক টার্গেট ----
  /// [month] মাসের সব ব্র্যান্ডের টার্গেট (ব্র্যান্ডের ক্রমে)।
  List<BrandTarget> targetsForMonth(String month) {
    final rows =
        targets.where((e) => e.month == month).toList();
    return _orderTargets(rows);
  }

  List<BrandTarget> get targetsForSelectedMonth =>
      targetsForMonth(selectedMonth);

  /// [month] মাসে [brandId]-র টার্গেট সারি (না থাকলে null)।
  BrandTarget? targetFor(String brandId, String month) {
    for (final t in targets) {
      if (t.brandId == brandId && t.month == month) return t;
    }
    return null;
  }

  /// ডাটাবেজে থাকা মাসগুলো (নতুন → পুরোনো); নির্বাচিত মাস
  /// না থাকলে সেটিও যোগ হয় — মাসের ড্রপডাউনের জন্য।
  List<String> get availableMonths {
    final months = targets
        .map((e) => e.month)
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (!months.contains(selectedMonth)) months.add(selectedMonth);
    months.sort();
    return months.reversed.toList();
  }

  /// দেখানো মাস বদলায়; ওই মাসে কোনো ব্র্যান্ডের সারি না
  /// থাকলে খালি সারি বানিয়ে সেভ করে।
  void selectMonth(String month) {
    if (month.isEmpty) return;
    selectedMonth = month;
    _ensureTargetsForMonth(month);
    notifyListeners();
  }

  // ---- টার্গেট ও ইনসেনটিভ (নির্বাচিত মাসের হিসাব) ----
  double get totalTargetAmount =>
      targetsForSelectedMonth.fold(0, (s, t) => s + t.targetAmount);
  double get totalAchievedAmount =>
      targetsForSelectedMonth.fold(0, (s, t) => s + t.achievedAmount);
  int get totalTargetQty =>
      targetsForSelectedMonth.fold(0, (s, t) => s + t.targetQty);
  int get totalAchievedQty =>
      targetsForSelectedMonth.fold(0, (s, t) => s + t.achievedQty);

  /// হিসাব-করা অর্জিত ইনসেনটিভ (নির্বাচিত মাস) — নিয়মের
  /// প্রতি-পিস হার × ওই ব্র্যান্ডের ওই মাসের অর্জিত পরিমাণ।
  /// এটি ক্লেইমের যোগফল নয়।
  double get totalIncentiveEarned =>
      earnedIncentiveForMonth(selectedMonth);

  /// পুরোনো হিসাব: অনুমোদিত/পরিশোধিত ক্লেইমের যোগফল।
  double get totalClaimedAmount => claims
      .where((c) => c.status != ClaimStatus.pending)
      .fold(0, (s, c) => s + c.amount);

  int get pendingClaims =>
      claims.where((c) => c.status == ClaimStatus.pending).length;

  /// একটি নিয়মে [month] মাসে অর্জিত ইনসেনটিভ।
  double earnedForRule(IncentiveRule rule, String month) {
    final t = targetFor(rule.brandId, month);
    if (t == null) return 0;
    return rule.earnedForQty(t.achievedQty);
  }

  /// [month] মাসে সব নিয়ম মিলিয়ে অর্জিত ইনসেনটিভ।
  double earnedIncentiveForMonth(String month) =>
      incentives.fold(0, (s, r) => s + earnedForRule(r, month));

  /// [month] মাসে ব্র্যান্ড অনুযায়ী অর্জিত ইনসেনটিভ।
  Map<String, double> earnedByBrand(String month) {
    final out = <String, double>{};
    for (final r in incentives) {
      out[r.brandId] = (out[r.brandId] ?? 0) + earnedForRule(r, month);
    }
    return out;
  }

  /// একটি নিয়মের [month] মাসের অর্জন থেকে ক্লেইম বানায়
  /// (সেভ করে না — ক্লেইম স্ট্রিম addClaim দিয়ে সেভ করবে)।
  Claim createClaimFromRule(IncentiveRule rule, String month) {
    final id = _newId();
    return Claim(
      id: id,
      brandId: rule.brandId,
      title: rule.title,
      amount: earnedForRule(rule, month),
      status: ClaimStatus.pending,
      date: DateTime.now(),
      referenceNo: AppDatabase.referenceNoForId(id),
    );
  }

  /// [month] মাসের অর্জন বিক্রির রেকর্ড থেকে আবার হিসাব করে:
  /// achievedQty = ওই ব্র্যান্ড+মাসের বিক্রির সংখ্যা,
  /// achievedAmount = মোট দামের যোগফল। সারি না থাকলে বানায়।
  /// (শুধু SaleRecord ধরা হয় — কিস্তি-বিক্রি আলাদা তালিকা।)
  Future<void> recalcAchievedForMonth(String month) async {
    var changed = false;
    for (final brand in initialTargets().map((e) => e.brandId)) {
      final sales = salesRecords
          .where((s) => s.brandId == brand && s.month == month)
          .toList();
      final qty = sales.length;
      final amount = sales.fold(0.0, (s, e) => s + e.totalPrice);
      final existing = targetFor(brand, month);
      if (existing != null &&
          (existing.achievedQty != qty ||
              existing.achievedAmount != amount)) {
        final updated = existing.copyWith(
            achievedQty: qty, achievedAmount: amount);
        final i = targets.indexOf(existing);
        if (i >= 0) targets[i] = updated;
        changed = true;
        await _persist(
            () => AppDatabase.instance.saveTarget(updated));
      } else if (existing == null && (qty > 0 || amount > 0)) {
        final row = BrandTarget(
            brandId: brand,
            month: month,
            achievedQty: qty,
            achievedAmount: amount);
        targets.add(row);
        targets = _orderTargets(targets);
        changed = true;
        await _persist(() => AppDatabase.instance.saveTarget(row));
      }
    }
    if (changed) notifyListeners();
  }

  /// পুরোনো সিগনেচার: t.month-ই মাসের চাবি; খালি থাকলে
  /// নির্বাচিত মাস ধরা হয়। (brandId, month) জোড়া মিলিয়ে
  /// আপডেট হয়; সারি না থাকলে নতুন সারি যোগ হয়।
  Future<void> updateTarget(String brandId, BrandTarget t) async {
    if (!await ensureDatabaseAvailable()) return;
    final month = t.month.isEmpty ? selectedMonth : t.month;
    final row = t.copyWith(month: month);
    final i = targets.indexWhere(
        (e) => e.brandId == brandId && e.month == month);
    if (i >= 0) {
      targets[i] = row;
    } else {
      targets.add(row);
      targets = _orderTargets(targets);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveTarget(row));
    await logAction(
        'target', row.brandId, 'update', '${row.brandId} ${row.month}');
  }

  Future<void> addIncentive(IncentiveRule r) async {
    if (!await ensureDatabaseAvailable()) return;
    incentives.add(r);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveIncentive(r));
    await logAction('incentive', r.id, 'create', r.title);
  }

  Future<void> removeIncentive(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    String removedTitle = '';
    for (final e in incentives) {
      if (e.id == id) {
        removedTitle = e.title;
        break;
      }
    }
    incentives.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteIncentive(id));
    await logAction('incentive', id, 'delete', removedTitle);
  }

  Future<void> addClaim(Claim c) async {
    if (!await ensureDatabaseAvailable()) return;
    final claim = c.referenceNo.isEmpty
        ? c.copyWith(referenceNo: AppDatabase.referenceNoForId(c.id))
        : c;
    claims.add(claim);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveClaim(claim));
    await logAction('claim', claim.id, 'create', claim.title);
  }

  Future<void> setClaimStatus(String id, ClaimStatus s) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = claims.indexWhere((e) => e.id == id);
    if (i >= 0) {
      claims[i] = claims[i].copyWith(status: s);
      notifyListeners();
      await _persist(() => AppDatabase.instance.saveClaim(claims[i]));
      await logAction(
          'claim', id, 'update', '${claims[i].title} → ${s.name}');
    }
  }


  Future<void> deleteClaim(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    String removedTitle = '';
    for (final e in claims) {
      if (e.id == id) {
        removedTitle = e.title;
        break;
      }
    }
    claims.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteClaim(id));
    await logAction('claim', id, 'delete', removedTitle);
  }

  /// EMI বিক্রি এডিট করা (মার্জ-সময়ে যোগ): একই id থাকলে
  /// বদলে দেয়, না থাকলে নতুন হিসেবে যোগ করে; যুক্ত
  /// SaleRecord থাকলে তার মোট দাম/পরিশোধ/মডেল/IMEI-ও বদলায়।
  Future<void> updateInstallmentSale(InstallmentSale sale) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = installmentSales.indexWhere((e) => e.id == sale.id);
    if (i >= 0) {
      installmentSales[i] = sale;
    } else {
      installmentSales.insert(0, sale);
    }
    final si =
        salesRecords.indexWhere((e) => e.installmentSaleId == sale.id);
    SaleRecord? updatedRecord;
    if (si >= 0) {
      updatedRecord = salesRecords[si].copyWith(
        totalPrice: sale.totalPrice,
        amountPaid: sale.downPayment,
        model: sale.model,
        imei: sale.imei,
      );
      salesRecords[si] = updatedRecord;
    }
    notifyListeners();
    await _persist(() async {
      await AppDatabase.instance.saveSale(sale);
      if (updatedRecord != null) {
        await AppDatabase.instance.saveSaleRecord(updatedRecord);
      }
    });
    await logAction('installment_sale', sale.id, 'update', sale.model);
    if (updatedRecord != null) {
      await recalcAchievedForMonth(updatedRecord.month);
    }
  }

  /// স্টক আইটেম বদলানো (replace semantics): স্টক স্ক্রিনের
  /// ফেরত-চিহ্নিতকরণে ব্যবহার হয়।
  Future<void> updateStockItem(StockItem item) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = stockItems.indexWhere((e) => e.id == item.id);
    final isNew = i < 0;
    if (i >= 0) {
      stockItems[i] = item;
    } else {
      stockItems.add(item);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveStockItem(item));
    await logAction(
        'stock', item.id, isNew ? 'create' : 'update', item.imei);
  }

  // ---- স্টক ----
  List<StockItem> stockForBrand(String brandId) =>
      stockItems.where((e) => e.brandId == brandId).toList();

  List<StockItem> get inStockItems =>
      stockItems.where((e) => e.status == StockStatus.inStock).toList();

  Future<void> addStockItem(StockItem item) async {
    if (!await ensureDatabaseAvailable()) return;
    if (item.imei.isNotEmpty &&
        stockItems.any((e) => e.imei == item.imei)) {
      lastDatabaseError = 'এই IMEI ইতিমধ্যে স্টকে আছে';
      notifyListeners();
      return;
    }
    stockItems.add(item);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveStockItem(item));
    await logAction('stock', item.id, 'create', item.imei);
  }

  /// শুধু স্টকে থাকা (in_stock) আইটেমই মোছা যায় — বিক্রি
  /// হয়ে যাওয়া আইটেম মোছা যাবে না।
  Future<void> removeStockItem(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = stockItems.indexWhere((e) => e.id == id);
    if (i < 0) return;
    if (stockItems[i].status != StockStatus.inStock) {
      lastDatabaseError = 'বিক্রি হয়ে যাওয়া স্টক মুছে ফেলা যাবে না';
      notifyListeners();
      return;
    }
    stockItems.removeAt(i);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteStockItem(id));
    await logAction('stock', id, 'delete', '');
  }

  // ---- বিক্রির রেকর্ড ----
  List<SaleRecord> salesForMonth(String month) =>
      salesRecords.where((e) => e.month == month).toList();

  List<SaleRecord> salesRecordsForBrand(String brandId) =>
      salesRecords.where((e) => e.brandId == brandId).toList();

  /// বিক্রি যোগ করে: যুক্ত স্টক আইটেম থাকলে সেটিকে sold
  /// করে saleId বসায়, ফোন দিয়ে কাস্টমার আপসার্ট করে,
  /// তারপর ওই মাসের অর্জন আবার হিসাব করে।
  Future<void> addSaleRecord(SaleRecord record) async {
    if (!await ensureDatabaseAvailable()) return;
    StockItem? soldItem;
    if (record.stockItemId.isNotEmpty) {
      final si =
          stockItems.indexWhere((e) => e.id == record.stockItemId);
      if (si >= 0 && stockItems[si].status == StockStatus.inStock) {
        soldItem = stockItems[si]
            .copyWith(status: StockStatus.sold, saleId: record.id);
        stockItems[si] = soldItem;
      }
    }
    Customer? upserted;
    if (record.customerPhone.isNotEmpty) {
      upserted = _upsertCustomerInMemory(
          record.customerName, record.customerPhone);
    }
    salesRecords.insert(0, record);
    notifyListeners();
    await _persist(() async {
      final db = AppDatabase.instance;
      await db.saveSaleRecord(record);
      if (soldItem != null) await db.saveStockItem(soldItem);
      if (upserted != null) await db.saveCustomer(upserted);
    });
    await logAction('sale', record.id, 'create', record.model);
    await recalcAchievedForMonth(record.month);
  }

  /// বিক্রি মোছে: এই বিক্রির মাধ্যমে sold হওয়া স্টক
  /// আইটেম থাকলে সেটিকে আবার in_stock করে, তারপর ওই
  /// মাসের অর্জন আবার হিসাব করে।
  Future<void> removeSaleRecord(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = salesRecords.indexWhere((e) => e.id == id);
    if (i < 0) return;
    final removed = salesRecords[i];
    StockItem? restored;
    if (removed.stockItemId.isNotEmpty) {
      final si =
          stockItems.indexWhere((e) => e.id == removed.stockItemId);
      if (si >= 0 &&
          stockItems[si].status == StockStatus.sold &&
          stockItems[si].saleId == id) {
        restored = stockItems[si]
            .copyWith(status: StockStatus.inStock, saleId: '');
        stockItems[si] = restored;
      }
    }
    salesRecords.removeAt(i);
    notifyListeners();
    await _persist(() async {
      final db = AppDatabase.instance;
      await db.deleteSaleRecord(id);
      if (restored != null) await db.saveStockItem(restored);
    });
    await logAction('sale', id, 'delete', removed.model);
    await recalcAchievedForMonth(removed.month);
  }

  // ---- কাস্টমার ----
  Customer? customerByPhone(String phone) {
    for (final c in customers) {
      if (c.phone == phone) return c;
    }
    return null;
  }

  /// ফোন দিয়ে কাস্টমার খোঁজে; না থাকলে নতুন বানায়, থাকলে
  /// নাম (ও NID, দেওয়া থাকলে) আপডেট করে। মেমরির কাজটুকু
  /// করে, সেভ করে না — কলার persist করে।
  Customer _upsertCustomerInMemory(String name, String phone,
      {String nid = ''}) {
    final i = customers.indexWhere((e) => e.phone == phone);
    if (i >= 0) {
      final updated = customers[i].copyWith(
        name: name.isNotEmpty ? name : customers[i].name,
        nid: nid.isNotEmpty ? nid : customers[i].nid,
      );
      customers[i] = updated;
      return updated;
    }
    final created = Customer(
      id: _newId(),
      name: name,
      phone: phone,
      nid: nid,
      createdAt: DateTime.now(),
    );
    customers.add(created);
    return created;
  }

  Future<void> addCustomer(Customer c) async {
    if (!await ensureDatabaseAvailable()) return;
    // ফোনে আগে থেকে থাকলে নাম/NID আপডেট হয় (আগের id থাকে);
    // না থাকলে দেওয়া Customer-টিই (তার id-সহ) যোগ হয়।
    final existing = customerByPhone(c.phone);
    final saved =
        existing == null ? c : existing.copyWith(name: c.name, nid: c.nid);
    if (existing == null) {
      customers.add(saved);
    } else {
      final i = customers.indexOf(existing);
      if (i >= 0) customers[i] = saved;
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveCustomer(saved));
    await logAction(
        'customer', saved.id, existing == null ? 'create' : 'update',
        saved.phone);
  }

  /// ফোন দিয়ে কাস্টমার আপসার্ট করে; তৈরি/আপডেট হওয়া
  /// কাস্টমার ফেরত দেয় (ডাটাবেজ না থাকলে null)।
  Future<Customer?> upsertCustomerByPhone(String name, String phone,
      {String nid = ''}) async {
    if (phone.isEmpty) return null;
    if (!await ensureDatabaseAvailable()) return null;
    final isNew = customerByPhone(phone) == null;
    final upserted =
        _upsertCustomerInMemory(name, phone, nid: nid);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveCustomer(upserted));
    await logAction('customer', upserted.id,
        isNew ? 'create' : 'update', phone);
    return upserted;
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

  Future<void> addInstallmentSale(InstallmentSale sale) async {
    if (!await ensureDatabaseAvailable()) return;
    installmentSales.insert(0, sale);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveSale(sale));
    await logAction('installment_sale', sale.id, 'create', sale.model);
  }

  Future<void> removeInstallmentSale(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    installmentSales.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteSale(id));
    await logAction('installment_sale', id, 'delete', '');
  }

  /// পার্টনারের টাকা ব্যাংকে এলে এই রিসিট যোগ হয়।
  Future<void> recordSettlementReceipt(
      String saleId, SettlementReceipt receipt) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = installmentSales.indexWhere((e) => e.id == saleId);
    if (i < 0) return;
    final sale = installmentSales[i];
    installmentSales[i] =
        sale.copyWith(receipts: [...sale.receipts, receipt]);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveSale(installmentSales[i]));
    await logAction('receipt', receipt.id, 'create',
        '${receipt.amount} (${receipt.bankReference})');
  }

  Future<void> removeSettlementReceipt(
      String saleId, String receiptId) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = installmentSales.indexWhere((e) => e.id == saleId);
    if (i < 0) return;
    final sale = installmentSales[i];
    installmentSales[i] = sale.copyWith(
        receipts:
            sale.receipts.where((r) => r.id != receiptId).toList());
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveSale(installmentSales[i]));
    await logAction('receipt', receiptId, 'delete', '');
  }

  // ---- দোকান / স্টাফ / রিটেইলার / পলিসি (Phase 2) ----

  /// [brandId] ব্র্যান্ডের সব পলিসি।
  List<Policy> policiesForBrand(String brandId) =>
      policies.where((e) => e.brandId == brandId).toList();

  /// [customerId] কাস্টমারের সব বিক্রির রেকর্ড (নতুন আগে)।
  List<SaleRecord> salesForCustomer(String customerId) =>
      salesRecords.where((e) => e.customerId == customerId).toList();

  /// রিপিট কাস্টমার — একাধিক বিক্রি আছে এমন কাস্টমার।
  List<Customer> get repeatCustomers {
    final counts = <String, int>{};
    for (final s in salesRecords) {
      if (s.customerId.isEmpty) continue;
      counts[s.customerId] = (counts[s.customerId] ?? 0) + 1;
    }
    return customers
        .where((c) => (counts[c.id] ?? 0) > 1)
        .toList();
  }

  Future<void> addShop(Shop shop) async {
    if (!await ensureDatabaseAvailable()) return;
    shops.add(shop);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveShop(shop));
    await logAction('shop', shop.id, 'create', shop.name);
  }

  Future<void> updateShop(Shop shop) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = shops.indexWhere((e) => e.id == shop.id);
    if (i >= 0) {
      shops[i] = shop;
    } else {
      shops.add(shop);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveShop(shop));
    await logAction('shop', shop.id, 'update', shop.name);
  }

  Future<void> removeShop(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    shops.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteShop(id));
    await logAction('shop', id, 'delete', '');
  }

  Future<void> addStaff(StaffMember member) async {
    if (!await ensureDatabaseAvailable()) return;
    staff.add(member);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveStaff(member));
    await logAction('staff', member.id, 'create', member.name);
  }

  Future<void> updateStaff(StaffMember member) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = staff.indexWhere((e) => e.id == member.id);
    if (i >= 0) {
      staff[i] = member;
    } else {
      staff.add(member);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveStaff(member));
    await logAction('staff', member.id, 'update', member.name);
  }

  Future<void> removeStaff(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    staff.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteStaff(id));
    await logAction('staff', id, 'delete', '');
  }

  Future<void> addRetailer(Retailer retailer) async {
    if (!await ensureDatabaseAvailable()) return;
    retailers.add(retailer);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveRetailer(retailer));
    await logAction('retailer', retailer.id, 'create', retailer.name);
  }

  Future<void> updateRetailer(Retailer retailer) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = retailers.indexWhere((e) => e.id == retailer.id);
    if (i >= 0) {
      retailers[i] = retailer;
    } else {
      retailers.add(retailer);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveRetailer(retailer));
    await logAction('retailer', retailer.id, 'update', retailer.name);
  }

  Future<void> removeRetailer(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    retailers.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteRetailer(id));
    await logAction('retailer', id, 'delete', '');
  }

  Future<void> addPolicy(Policy policy) async {
    if (!await ensureDatabaseAvailable()) return;
    policies.add(policy);
    notifyListeners();
    await _persist(() => AppDatabase.instance.savePolicy(policy));
    await logAction('policy', policy.id, 'create', policy.title);
  }

  Future<void> updatePolicy(Policy policy) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = policies.indexWhere((e) => e.id == policy.id);
    if (i >= 0) {
      policies[i] = policy;
    } else {
      policies.add(policy);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.savePolicy(policy));
    await logAction('policy', policy.id, 'update', policy.title);
  }

  Future<void> removePolicy(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    policies.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deletePolicy(id));
    await logAction('policy', id, 'delete', '');
  }

  // ---- পার্টনার SLA ----

  /// [partnerId] পার্টনারের SLA (দিন) — সেট করা না থাকলে null।
  int? slaDaysForPartner(String partnerId) =>
      partnerSettings[partnerId]?.slaDays;

  /// বিক্রির তারিখ + SLA দিন থেকে প্রত্যাশিত সেটেলমেন্টের তারিখ।
  /// slaDays null হলে null (জানা নেই — বানানো তারিখ নয়)।
  DateTime? expectedSettlementDateFor(DateTime saleDate, int? slaDays) {
    if (slaDays == null) return null;
    return saleDate.add(Duration(days: slaDays));
  }

  /// পার্টনারের SLA সেটিং সেভ করে (partnerId দিয়ে replace)।
  Future<void> savePartnerSetting(PartnerSetting setting) async {
    if (!await ensureDatabaseAvailable()) return;
    partnerSettings[setting.partnerId] = setting;
    notifyListeners();
    await _persist(
        () => AppDatabase.instance.savePartnerSetting(setting));
    await logAction('partner_setting', setting.partnerId, 'update',
        'SLA ${setting.slaDays ?? '-'} দিন');
  }

  Future<void> removePartnerSetting(String partnerId) async {
    if (!await ensureDatabaseAvailable()) return;
    partnerSettings.remove(partnerId);
    notifyListeners();
    await _persist(
        () => AppDatabase.instance.deletePartnerSetting(partnerId));
    await logAction('partner_setting', partnerId, 'delete', '');
  }

  // ---- ক্যাশ বুক ও ব্যাংক অ্যাকাউন্ট (P2-4) ----

  /// একই ক্যালেন্ডার দিন কি না (সময়ের অংশ বাদ দিয়ে)।
  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// [date] দিনের সব ক্যাশ বইয়ের লাইন (নতুন আগে)।
  List<CashBookEntry> entriesForDate(DateTime date) {
    final list = cashBookEntries
        .where((e) => _sameDay(e.entryDate, date))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// [month] ('yyyy-MM') মাসের সব ক্যাশ বইয়ের লাইন।
  List<CashBookEntry> entriesForMonth(String month) =>
      cashBookEntries
          .where((e) =>
              '${e.entryDate.year.toString().padLeft(4, '0')}-'
                      '${e.entryDate.month.toString().padLeft(2, '0')}' ==
                  month)
          .toList();

  /// সক্রিয় ব্যাংক অ্যাকাউন্টগুলোর ওপেনিং ব্যালেন্সের মোট।
  /// অ্যাকাউন্ট না থাকলে ০ — বানানো ব্যালেন্স নয়।
  int get totalOpeningBalance => bankAccounts
      .where((a) => a.isActive)
      .fold(0, (s, a) => s + a.openingBalance);

  /// [date]-র দিনে জমা হওয়া মোট — ব্যাংক ডিপোজিট
  /// জমা নয়, তাই সবসময় বাদ যায়।
  int jomaTotalForDate(DateTime date) => entriesForDate(date)
      .where((e) =>
          e.type == CashBookEntryType.joma && !e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  /// [date]-র দিনে খরচের মোট — ব্যাংক ডিপোজিট খরচ নয়,
  /// তাই সবসময় বাদ যায়।
  int khorochTotalForDate(DateTime date) => entriesForDate(date)
      .where((e) =>
          e.type == CashBookEntryType.khoroch && !e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  /// [date]-র দিনে ব্যাংক ডিপোজিটের মোট (ধরন নির্বিশেষে)।
  int bankDepositTotalForDate(DateTime date) => entriesForDate(date)
      .where((e) => e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  /// [e] লাইনের তারিখ [date] দিনের সমান বা আগের কি না
  /// (শুধু তারিখের অংশ ধরে)।
  static bool _isOnOrBefore(CashBookEntry e, DateTime date) {
    final d = DateTime(e.entryDate.year, e.entryDate.month,
        e.entryDate.day);
    final cutoff = DateTime(date.year, date.month, date.day);
    return !d.isAfter(cutoff);
  }

  /// [date] পর্যন্ত (ওই দিনসহ) জমার মোট — ডিপোজিট বাদ।
  int _jomaUpTo(DateTime date) => cashBookEntries
      .where((e) =>
          _isOnOrBefore(e, date) &&
          e.type == CashBookEntryType.joma &&
          !e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  /// [date] পর্যন্ত (ওই দিনসহ) খরচের মোট — ডিপোজিট বাদ।
  int _khorochUpTo(DateTime date) => cashBookEntries
      .where((e) =>
          _isOnOrBefore(e, date) &&
          e.type == CashBookEntryType.khoroch &&
          !e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  /// [date] পর্যন্ত (ওই দিনসহ) ব্যাংক ডিপোজিটের মোট।
  int _bankDepositsUpTo(DateTime date) => cashBookEntries
      .where((e) => _isOnOrBefore(e, date) && e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  /// [date] দিনের শেষে ক্যাশের জের (closing balance)।
  ///
  /// সূত্র: ওপেনিং ব্যালেন্স (সক্রিয় অ্যাকাউন্টের মোট)
  ///   + ওই দিন পর্যন্ত সব জমা − ওই দিন পর্যন্ত সব খরচ।
  /// জমা/খরচে ব্যাংক ডিপোজিট কখনো ধরা হয় না — ডিপোজিট
  /// খরচ নয়, টাকা শুধু হাত থেকে ব্যাংকে গেছে।
  /// includeBankDeposits == true হলে ডিপোজিটও ক্যাশ থেকে
  /// বেরিয়ে যাওয়া টাকা ধরে জের থেকে বাদ যায় (টাকা ব্যাংকে
  /// গেছে, হাতে নেই); false (ডিফল্ট) হলে ডিপোজিট জেরে
  /// কোনো প্রভাব ফেলে না, শুধু আলাদা দেখানো হয়।
  int dailyClosingBalance(DateTime date,
      {bool includeBankDeposits = false}) {
    final base =
        totalOpeningBalance + _jomaUpTo(date) - _khorochUpTo(date);
    if (!includeBankDeposits) return base;
    return base - _bankDepositsUpTo(date);
  }

  /// [month] মাসে বিভাগ (ব্র্যান্ড id বা 'other') অনুযায়ী
  /// জমার মোট — ব্যাংক ডিপোজিট বাদ।
  Map<String, int> monthlyJomaByCategory(String month) {
    final out = <String, int>{};
    for (final e in entriesForMonth(month)) {
      if (e.type != CashBookEntryType.joma || e.isBankDeposit) {
        continue;
      }
      out[e.category] = (out[e.category] ?? 0) + e.amount;
    }
    return out;
  }

  /// [month] মাসে বিভাগ (ব্র্যান্ড id বা 'other') অনুযায়ী
  /// খরচের মোট — ব্যাংক ডিপোজিট বাদ (খরচ নয়)।
  Map<String, int> monthlyKhorochByCategory(String month) {
    final out = <String, int>{};
    for (final e in entriesForMonth(month)) {
      if (e.type != CashBookEntryType.khoroch || e.isBankDeposit) {
        continue;
      }
      out[e.category] = (out[e.category] ?? 0) + e.amount;
    }
    return out;
  }

  /// [month] মাসে জমার মোট (ডিপোজিট বাদ)।
  int monthlyJomaTotal(String month) =>
      monthlyJomaByCategory(month).values.fold(0, (s, v) => s + v);

  /// [month] মাসে খরচের মোট (ডিপোজিট বাদ)।
  int monthlyKhorochTotal(String month) =>
      monthlyKhorochByCategory(month).values.fold(0, (s, v) => s + v);

  /// [month] মাসে ব্যাংক ডিপোজিটের মোট (ধরন নির্বিশেষে)।
  int monthlyBankDepositTotal(String month) => entriesForMonth(month)
      .where((e) => e.isBankDeposit)
      .fold(0, (s, e) => s + e.amount);

  Future<void> addCashBookEntry(CashBookEntry entry) async {
    if (!await ensureDatabaseAvailable()) return;
    cashBookEntries.insert(0, entry);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveCashBookEntry(entry));
    await logAction('cash_book_entry', entry.id, 'create',
        '${entry.type.labelBn} ${entry.amount}');
  }

  Future<void> updateCashBookEntry(CashBookEntry entry) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = cashBookEntries.indexWhere((e) => e.id == entry.id);
    if (i >= 0) {
      cashBookEntries[i] = entry;
    } else {
      cashBookEntries.insert(0, entry);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveCashBookEntry(entry));
    await logAction('cash_book_entry', entry.id, 'update',
        '${entry.type.labelBn} ${entry.amount}');
  }

  Future<void> deleteCashBookEntry(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    cashBookEntries.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(
        () => AppDatabase.instance.deleteCashBookEntry(id));
    await logAction('cash_book_entry', id, 'delete', '');
  }

  Future<void> addBankAccount(BankAccount account) async {
    if (!await ensureDatabaseAvailable()) return;
    bankAccounts.add(account);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveBankAccount(account));
    await logAction('bank_account', account.id, 'create', account.name);
  }

  Future<void> updateBankAccount(BankAccount account) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = bankAccounts.indexWhere((e) => e.id == account.id);
    if (i >= 0) {
      bankAccounts[i] = account;
    } else {
      bankAccounts.add(account);
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveBankAccount(account));
    await logAction('bank_account', account.id, 'update', account.name);
  }

  Future<void> deleteBankAccount(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    String removedName = '';
    for (final a in bankAccounts) {
      if (a.id == id) {
        removedName = a.name;
        break;
      }
    }
    bankAccounts.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteBankAccount(id));
    await logAction('bank_account', id, 'delete', removedName);
  }

  // ---- লাভ-ক্ষতি (P&L, v5) ----
  //
  // নিয়ম (profit_calc.dart-এ সূত্রসহ লেখা):
  // - প্রতি বিক্রির লাভ = বিক্রয়মূল্য − ক্রয়মূল্য − ফাইন্যান্স ফি
  //   (EMI হলে; নগদে ফি ০)।
  // - cost ≤ ০ মানেই অজানা — লাভ null, মোটে ধরা হয় না।
  // - মডেলের ডিফল্ট cost (ModelCost) লাভের হিসাবে বসে না;
  //   সেটি শুধু স্টকে তোলার সময় prefill-এর জন্য।
  // - ইনসেনটিভ মাস/নিয়মভিত্তিক (earnedIncentiveForMonth) —
  //   প্রতি বিক্রিতে ভাগ করা হয় না; statement-এ আলাদা লাইন।

  /// [brandId] + [model]-এর ডিফল্ট ক্রয়মূল্য — না থাকলে null।
  /// শুধু স্টকে তোলার সময় prefill-এর জন্য; লাভের হিসাবে
  /// এটি ব্যবহার করা হয় না (দেখুন costForSale)।
  double? modelDefaultCost(String brandId, String model) {
    final m = model.trim();
    for (final c in modelCosts) {
      if (c.brandId == brandId && c.model == m) return c.defaultCost;
    }
    return null;
  }

  /// (ব্র্যান্ড, মডেল)-এর ডিফল্ট ক্রয়মূল্য সেভ করে
  /// (একই জোড়া থাকলে আপডেট হয়)। [cost] ০-এর বেশি হতেই
  /// হবে — না হলে কিছু সেভ হয় না, lastDatabaseError বসে।
  Future<void> saveModelCost(
      String brandId, String model, double cost) async {
    if (!await ensureDatabaseAvailable()) return;
    final m = model.trim();
    if (cost <= 0) {
      lastDatabaseError = 'ক্রয়মূল্য ০-এর বেশি হতে হবে';
      notifyListeners();
      return;
    }
    final i = modelCosts.indexWhere(
        (e) => e.brandId == brandId && e.model == m);
    final isNew = i < 0;
    final saved = isNew
        ? ModelCost(
            id: newId(),
            brandId: brandId,
            model: m,
            defaultCost: cost,
            updatedAt: DateTime.now(),
          )
        : modelCosts[i].copyWith(
            defaultCost: cost, updatedAt: DateTime.now());
    if (isNew) {
      modelCosts.add(saved);
    } else {
      modelCosts[i] = saved;
    }
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveModelCost(saved));
    await logAction('model_cost', saved.id, isNew ? 'create' : 'update',
        '$brandId $m');
  }

  /// মডেলের ডিফল্ট ক্রয়মূল্য মুছে ফেলে।
  Future<void> removeModelCost(String id) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = modelCosts.indexWhere((e) => e.id == id);
    if (i < 0) return;
    final removed = modelCosts[i];
    modelCosts.removeAt(i);
    notifyListeners();
    await _persist(() => AppDatabase.instance.deleteModelCost(id));
    await logAction('model_cost', id, 'delete',
        '${removed.brandId} ${removed.model}');
  }

  /// [sale]-এর ক্রয়মূল্য: বিক্রির costPrice (> ০) না হলে
  /// যুক্ত স্টক আইটেমের cost (> ০) — দুটোই না থাকলে null
  /// (অজানা)। মডেলের ডিফল্ট cost এখানে বসে না।
  double? costForSale(SaleRecord sale) {
    if (sale.costPrice != null && sale.costPrice! > 0) {
      return sale.costPrice;
    }
    if (sale.stockItemId.isNotEmpty) {
      for (final item in stockItems) {
        if (item.id == sale.stockItemId && item.cost > 0) {
          return item.cost;
        }
      }
    }
    return null;
  }

  /// [sale]-এর ফাইন্যান্স ফি: যুক্ত কিস্তি-বিক্রির সব
  /// সেটেলমেন্ট রিসিটের feeAmount-এর যোগফল। নগদ বিক্রি বা
  /// যুক্ত কিস্তি-বিক্রি না থাকলে ০।
  double feesForSale(SaleRecord sale) {
    if (sale.saleType == SaleType.cash ||
        sale.installmentSaleId.isEmpty) {
      return 0;
    }
    for (final s in installmentSales) {
      if (s.id == sale.installmentSaleId) {
        return s.receipts.fold(0.0, (sum, r) => sum + r.feeAmount);
      }
    }
    return 0;
  }

  /// [sale]-এর লাভের হিসাব (profit_calc.dart দেখুন)।
  /// ক্রয়মূল্য অজানা হলে ফেরত SaleProfit-এর profit null।
  profit_calc.SaleProfit profitForSale(SaleRecord sale) =>
      profit_calc.profitForSale(
        sale: sale,
        stockCost: sale.stockItemId.isEmpty
            ? null
            : _stockCostById(sale.stockItemId),
        feeTotal: feesForSale(sale),
      );

  double? _stockCostById(String stockItemId) {
    for (final item in stockItems) {
      if (item.id == stockItemId) return item.cost;
    }
    return null;
  }

  /// ফিল্টার করা বিক্রির লাভের তালিকা — [from]/[to] দিনের
  /// সীমা (দিনের শুরু/শেষ ধরে, দুই প্রান্তসহ), [brandId]
  /// ব্র্যান্ড, [channel] নগদ/কিস্তি। কোনো ফিল্টার না দিলে
  /// সব বিক্রি।
  List<profit_calc.SaleProfit> profitsForPeriod({
    DateTime? from,
    DateTime? to,
    String? brandId,
    SaleType? channel,
  }) {
    final fromDay = from == null
        ? null
        : DateTime(from.year, from.month, from.day);
    final toDay = to == null
        ? null
        : DateTime(to.year, to.month, to.day, 23, 59, 59, 999, 999);
    final out = <profit_calc.SaleProfit>[];
    for (final sale in salesRecords) {
      if (fromDay != null && sale.saleDate.isBefore(fromDay)) continue;
      if (toDay != null && sale.saleDate.isAfter(toDay)) continue;
      if (brandId != null && sale.brandId != brandId) continue;
      if (channel != null && sale.saleType != channel) continue;
      out.add(profitForSale(sale));
    }
    return out;
  }

  /// এখনো স্টকে থাকা (in_stock) মোবাইলগুলোর ক্রয়মূল্যের
  /// যোগফল — শুধু cost > ০ আইটেম; অজানা-খরচের আইটেম
  /// এই মোটে ধরা হয় না (দেখুন unsoldStockUnknownCostCount)।
  double unsoldStockValue() => inStockItems
      .where((e) => e.cost > 0)
      .fold(0.0, (s, e) => s + e.cost);

  /// স্টকে থাকা কিন্তু ক্রয়মূল্য অজানা (cost ≤ ০)
  /// আইটেমের সংখ্যা — unsoldStockValue-তে ধরা হয়নি।
  int get unsoldStockUnknownCostCount =>
      inStockItems.where((e) => e.cost <= 0).length;

  /// [saleId] বিক্রির ক্রয়মূল্য বসায়/বদলায়।
  /// [cost] null বা ≤ ০ হলে অজানা হয়ে যায় (মুছে যায়)।
  Future<void> updateSaleCostPrice(String saleId, double? cost) async {
    if (!await ensureDatabaseAvailable()) return;
    final i = salesRecords.indexWhere((e) => e.id == saleId);
    if (i < 0) return;
    final effective = (cost != null && cost > 0) ? cost : null;
    final updated = effective == null
        ? salesRecords[i].copyWith(clearCostPrice: true)
        : salesRecords[i].copyWith(costPrice: effective);
    salesRecords[i] = updated;
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveSaleRecord(updated));
    await logAction('sale', saleId, 'update',
        'costPrice ${effective?.toStringAsFixed(0) ?? 'অজানা'}');
  }

  /// [stockItemId] স্টক আইটেমের ক্রয়মূল্য বসায়/বদলায়।
  /// [cost] ০ হলে অজানা (cost ≤ ০ মানেই অজানা); ঋণাত্মক
  /// হলে কিছু বদলায় না, lastDatabaseError বসে।
  Future<void> updateStockCost(String stockItemId, double cost) async {
    if (!await ensureDatabaseAvailable()) return;
    if (cost < 0) {
      lastDatabaseError = 'ক্রয়মূল্য ঋণাত্মক হবে না';
      notifyListeners();
      return;
    }
    final i = stockItems.indexWhere((e) => e.id == stockItemId);
    if (i < 0) return;
    final updated = stockItems[i].copyWith(cost: cost);
    stockItems[i] = updated;
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveStockItem(updated));
    await logAction('stock', stockItemId, 'update',
        'cost ${cost.toStringAsFixed(0)}');
  }

  /// [from]–[to] সময়ে ক্যাশ বুকের খরচের মোট (টাকা) —
  /// ব্যাংক ডিপোজিট খরচ নয়, তাই বাদ যায়। সীমা না দিলে
  /// সব সময়ের খরচ।
  double cashExpensesForPeriod({DateTime? from, DateTime? to}) {
    final fromDay = from == null
        ? null
        : DateTime(from.year, from.month, from.day);
    final toDay = to == null
        ? null
        : DateTime(to.year, to.month, to.day, 23, 59, 59, 999, 999);
    var total = 0.0;
    for (final e in cashBookEntries) {
      if (e.type != CashBookEntryType.khoroch || e.isBankDeposit) {
        continue;
      }
      if (fromDay != null && e.entryDate.isBefore(fromDay)) continue;
      if (toDay != null && e.entryDate.isAfter(toDay)) continue;
      total += e.amount;
    }
    return total;
  }

  /// [month] ('yyyy-MM') মাসের লাভ-ক্ষতির বিবরণী:
  /// নিট = Σ বিক্রির লাভ + অর্জিত ইনসেনটিভ − ক্যাশ বুকের খরচ।
  /// ফি প্রতি বিক্রির লাভেই বাদ গেছে — নিটে আর বাদ যায় না
  /// (profit_calc.statementForPeriod দেখুন)।
  profit_calc.ProfitStatement profitStatementForMonth(String month) {
    final parts = month.split('-');
    final y = int.tryParse(parts.isNotEmpty ? parts[0] : '') ??
        DateTime.now().year;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ??
        DateTime.now().month;
    final from = DateTime(y, m, 1);
    final to = DateTime(y, m + 1, 0);
    final profits = profitsForPeriod(from: from, to: to);
    final fees = profits.fold(0.0, (s, p) => s + p.feeTotal);
    return profit_calc.statementForPeriod(
      sales: profits,
      earnedIncentive: earnedIncentiveForMonth(month),
      cashExpenses: monthlyKhorochTotal(month).toDouble(),
      totalFees: fees,
    );
  }

  // ---- ব্যাকআপ রেকর্ড (মেটাডেটা, P1-10) ----

  /// অ্যাপে তৈরি একটি ব্যাকআপ ফাইলের মেটাডেটা সেভ করে।
  Future<void> saveBackupRecord(BackupRecord record) async {
    if (!await ensureDatabaseAvailable()) return;
    backupRecords.insert(0, record);
    notifyListeners();
    await _persist(() => AppDatabase.instance.saveBackupRecord(record));
  }

  // ---- ব্যাকআপ / রিস্টোর ----

  /// বর্তমান সব ডেটা ব্যাকআপ-ফরম্যাটে সাজায়।
  /// backupRecords বাদ — সেটি ব্যাকআপের মেটাডেটা, রিস্টোর হয় না।
  Map<String, dynamic> backupData() => {
        'targets': targets.map((e) => e.toJson()).toList(),
        'incentives': incentives.map((e) => e.toJson()).toList(),
        'claims': claims.map((e) => e.toJson()).toList(),
        'installmentSales':
            installmentSales.map((e) => e.toJson()).toList(),
        'stockItems': stockItems.map((e) => e.toJson()).toList(),
        'sales': salesRecords.map((e) => e.toJson()).toList(),
        'customers': customers.map((e) => e.toJson()).toList(),
        'shops': shops.map((e) => e.toJson()).toList(),
        'staff': staff.map((e) => e.toJson()).toList(),
        'retailers': retailers.map((e) => e.toJson()).toList(),
        'policies': policies.map((e) => e.toJson()).toList(),
        'cashBookEntries':
            cashBookEntries.map((e) => e.toJson()).toList(),
        'bankAccounts': bankAccounts.map((e) => e.toJson()).toList(),
        'auditLog': auditLog.map((e) => e.toJson()).toList(),
        'partnerSettings':
            partnerSettings.values.map((e) => e.toJson()).toList(),
        // v5: মডেলের ডিফল্ট ক্রয়মূল্য। sales.costPrice
        // SaleRecord.toJson-এর ভেতরেই যায় ('sales' কী-তে)।
        'modelCosts': modelCosts.map((e) => e.toJson()).toList(),
      };

  /// যাচাই করা ব্যাকআপ JSON থেকে সব ডেটা রিস্টোর করে —
  /// আগের ডেটা পুরোপুরি বদলে যায়, ডাটাবেজেও সেভ হয়।
  /// v1 ব্যাকআপে stockItems/sales/customers থাকে না, v1/v2-তে
  /// shops/staff/retailers/policies/auditLog/partnerSettings
  /// থাকে না, v1/v2/v3-তে users/cashBookEntries/bankAccounts/
  /// syncConflicts থাকে না, v1–v4-তে modelCosts থাকে না —
  /// তখন খালি তালিকা ধরা হয় (পুরোনো ব্যাকআপেও রিস্টোর চলে)।
  /// পুরোনো বিক্রির costPrice না থাকলে null (অজানা) ধরা হয়।
  /// backupRecords রিস্টোর হয় না (এই ডিভাইসের মেটাডেটা
  /// অটুট থাকে)। users ও syncConflicts-এর কোনো ইন-মেমরি
  /// তালিকা এই প্রোভাইডারে নেই (users LockProvider-এ থাকে)
  /// — সেগুলো শুধু পার্স করে importAll-এ পাঠানো হয়, যাতে
  /// ডাটাবেজে রিস্টোর হয়।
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
    final newStockItems = parse('stockItems', StockItem.fromJson);
    final newSaleRecords = parse('sales', SaleRecord.fromJson);
    final newCustomers = parse('customers', Customer.fromJson);
    final newShops = parse('shops', Shop.fromJson);
    final newStaff = parse('staff', StaffMember.fromJson);
    final newRetailers = parse('retailers', Retailer.fromJson);
    final newPolicies = parse('policies', Policy.fromJson);
    final newAuditLog = parse('auditLog', AuditLogEntry.fromJson);
    final newPartnerSettings =
        parse('partnerSettings', PartnerSetting.fromJson);
    // v4-তে নতুন অংশ (v1–v3 ব্যাকআপে না থাকলে খালি তালিকা)।
    final newUsers = parse('users', AppUser.fromJson);
    final newCashBookEntries =
        parse('cashBookEntries', CashBookEntry.fromJson);
    final newBankAccounts = parse('bankAccounts', BankAccount.fromJson);
    final newSyncConflicts =
        parse('syncConflicts', SyncConflict.fromJson);
    // v5-তে নতুন অংশ (v1–v4 ব্যাকআপে না থাকলে খালি তালিকা)।
    final newModelCosts = parse('modelCosts', ModelCost.fromJson);

    targets = newTargets;
    incentives = newIncentives;
    claims = newClaims;
    installmentSales = newSales;
    stockItems = newStockItems;
    salesRecords = newSaleRecords;
    customers = newCustomers;
    shops = newShops;
    staff = newStaff;
    retailers = newRetailers;
    policies = newPolicies;
    cashBookEntries = newCashBookEntries;
    bankAccounts = newBankAccounts;
    auditLog = newAuditLog;
    partnerSettings = {
      for (final s in newPartnerSettings) s.partnerId: s,
    };
    modelCosts = newModelCosts;
    notifyListeners();

    if (databaseAvailable) {
      await AppDatabase.instance.importAll(
        targets: newTargets,
        incentives: newIncentives,
        claims: newClaims,
        sales: newSales,
        stockItems: newStockItems,
        salesRecords: newSaleRecords,
        customers: newCustomers,
        shops: newShops,
        staff: newStaff,
        retailers: newRetailers,
        policies: newPolicies,
        auditLog: newAuditLog,
        partnerSettings: newPartnerSettings,
        users: newUsers,
        cashBookEntries: newCashBookEntries,
        bankAccounts: newBankAccounts,
        syncConflicts: newSyncConflicts,
        modelCosts: newModelCosts,
      );
      // ডাটাবেজে আসলে যা বসলো, মেমরিতে ঠিক তাই পড়া।
      targets = _orderTargets(await AppDatabase.instance.loadTargets());
      incentives = await AppDatabase.instance.loadIncentives();
      claims = await AppDatabase.instance.loadClaims();
      installmentSales = await AppDatabase.instance.loadSales();
      stockItems = await AppDatabase.instance.loadStockItems();
      salesRecords = await AppDatabase.instance.loadSaleRecords();
      customers = await AppDatabase.instance.loadCustomers();
      shops = await AppDatabase.instance.loadShops();
      staff = await AppDatabase.instance.loadStaff();
      retailers = await AppDatabase.instance.loadRetailers();
      policies = await AppDatabase.instance.loadPolicies();
      cashBookEntries =
          await AppDatabase.instance.loadCashBookEntries();
      bankAccounts = await AppDatabase.instance.loadBankAccounts();
      auditLog = await AppDatabase.instance.loadAuditLog();
      partnerSettings = {
        for (final s in await AppDatabase.instance.loadPartnerSettings())
          s.partnerId: s,
      };
      modelCosts = await AppDatabase.instance.loadModelCosts();
      lastDatabaseError = null;
    }
    // রিস্টোর করা ডেটায় নির্বাচিত মাসের সারি না থাকলে বানানো।
    _ensureTargetsForMonth(selectedMonth);
    notifyListeners();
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
