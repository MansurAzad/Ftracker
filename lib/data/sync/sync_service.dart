// অফলাইন-ফার্স্ট সিঙ্ক (P2-1) — শেয়ার করা JSON ফাইল দিয়ে।
//
// কোনো সার্ভার / ব্যাকএন্ড নেই — সিঙ্ক হয় BackupService-এর
// v4 ব্যাকআপ JSON ফাইলটি শেয়ার করে: এক ডিভাইস থেকে
// "সিঙ্ক ফাইল পাঠান" (WhatsApp / ইমেইল / Drive-এ ফাইল পাঠানো),
// অন্য ডিভাইসে "সিঙ্ক ফাইল নিন" (ফাইলটি নিয়ে মার্জ করা)।
// সিঙ্ক ফাইল আর ব্যাকআপ ফাইল একই ফরম্যাট — পার্থক্য শুধু
// ব্যবহারের: ব্যাকআপ পুরো ডেটা বদলে রিস্টোর করে (importAll),
// সিঙ্ক মার্জ করে — কিছু মোছে না (নিচের নিয়ম দেখুন)।
//
// ---------- সংঘাতের নিয়ম (newer-wins + লগ) ----------
// ১. অন্য ফাইলে আছে, এই ফোনে নেই → নতুন রেকর্ড যোগ হয়।
// ২. এই ফোনে আছে, অন্য ফাইলে নেই → স্থানীয় রেকর্ড যেমন
//    আছে তেমন থাকে — সিঙ্কে কখনো স্থানীয় ডেটা মোছা হয় না।
//    (মোছা সিঙ্ক হয় না — মুছে ফেলা রেকর্ড অন্য ডিভাইসে
//    আবার ফিরবে না, তবে মুছে ফেলার তথ্যও ছড়ায় না।)
// ৩. দুই জায়গায় একই রেকর্ড, বিষয়বস্তু এক → কিছু করা হয় না।
// ৪. দুই জায়গায় একই রেকর্ড, বিষয়বস্তু আলাদা → সংঘাত:
//    - যেখানে সময়ের ফিল্ড আছে (নিচের তালিকা), নতুন সময়ের
//      দিকটি জেতে; সময় সমান বা কোনো দিকেই সময় না থাকলে
//      অন্য ডিভাইসের (remote) মান জেতে — যাতে পাঠানো ফাইল
//      আসলেই অন্য ডিভাইসে পৌঁছায় (local-wins হলে দুই
//      ডিভাইস কখনো এক হতো না)।
//    - আলাদা হওয়া প্রতিটি ফিল্ডের জন্য sync_conflicts-এ
//      একটি সারি লেখা হয়: local_value / remote_value /
//      chosen ('local' / 'remote') সহ — হেরে যাওয়া মানটি
//      লগে সংরক্ষিত থাকে, চুপচাপ হারায় না। SyncConflict
//      মডেলের chosen/resolvedAt তখনই বসে (স্বয়ংক্রিয়
//      মীমাংসা), ব্যবহারকারী পরে লগ দেখে যাচাই করতে পারেন।
//    - সময়ের ফিল্ড প্রতি এনটিটি: customers / shops / staff /
//      retailers / policies / users / cashBookEntries /
//      bankAccounts / auditLog / syncConflicts → createdAt;
//      claims → date; installmentSales / sales → saleDate;
//      stockItems → stockInDate; modelCosts → updatedAt.
//      cashBookEntries-এ entryDate-ও আছে, তবে createdAt-ই
//      নেওয়া হয়। targets /
//      incentives / partnerSettings-এ কোনো সময়ের ফিল্ড নেই —
//      সেগুলোতে শুধু content hash দিয়ে পার্থক্য ধরা হয়, আর
//      সংঘাতে remote জেতে (উপরের নিয়ম)।
//    - সতর্কতা: createdAt / saleDate / date — এগুলোর
//      কোনোটিই আসল updated_at নয়। একই রেকর্ড দুই জায়গায়
//      বদলালে createdAt দুই দিকেই এক থাকে (তৈরির সময়),
//      তাই সেটি দিয়ে "কে পরে বদলেছে" বলা যায় না —
//      সমান সময়ে remote-জেতা tie-break-ই তখন কাজ করে।
//      স্কিমায় updated_at কলাম যোগ হলে এই নিয়মটি সেখানেই
//      বদলাতে হবে (দেখুন _EntitySync.timeKey)।
// ৫. auditLog ও syncConflicts শুধু যোগ হয় (union): একই id-র
//    সারি থাকলে স্থানীয়টিই থাকে, কখনো ওভাররাইট হয় না —
//    লগের ইতিহাস বদলানো যাবে না।
// ৬. রিসিট (settlement_receipts) আলাদা মার্জ হয় না —
//    installmentSale রেকর্ডেরই অংশ হিসেবে আসে/যায়।
//
// ---------- pendingChangeCount-এর আনুমানিক হিসাব ----------
// স্কিমায় কোনো updated_at নেই, তাই "শেষ সিঙ্কের পর বদলানো
// রেকর্ড"-এর নিখুঁত গণনা সম্ভব নয়। হিসাবটি এইভাবে হয়:
// শেষ সিঙ্কের সময় (SharedPreferences-এ রাখা) থেকে পরে
// সময়ের ফিল্ড আছে এমন রেকর্ড গোনা হয় (উপরের তালিকার
// timeKey দিয়ে)। এর মানে:
// - নতুন রেকর্ড (createdAt শেষ সিঙ্কের পরে) গোনা হয়।
// - পুরোনো রেকর্ডে শুধু বদল (edit) গোনা হয় না —
//   createdAt বদলায় না বলে সেটি ধরা পড়ে না।
// - targets / incentives / partnerSettings-এর কোনো বদলই
//   গোনা হয় না — সেগুলোতে সময়ের ফিল্ডই নেই।
// - claims / বিক্রির ক্ষেত্রে ব্যবসায়িক তারিখ (date /
//   saleDate) ধরা হয় — পুরোনো তারিখের বিক্রি পরে এন্ট্রি
//   করলে সেটি গোনায় আসবে না।
// অর্থাৎ সংখ্যাটি একটি নিম্নসীমা (lower bound): আসল
// অপেক্ষমাণ পরিবর্তন এর চেয়ে বেশি হতে পারে, কম নয় —
// "০" মানে "নতুন কিছু নেই" নয়, "নতুন রেকর্ড নেই" মাত্র।
// কখনো সিঙ্ক না হলে মোট রেকর্ড সংখ্যাই ফেরত যায় (সবই
// অপেক্ষমাণ)। সঠিক হিসাবের জন্য স্কিমায় updated_at
// যোগ করতে হবে — সেটি এই টাস্কের বাইরে (AppDatabase
// বদলানো এই স্ট্রিমে নিষেধ)।
//
// ---------- Google Drive হুক-পয়েন্ট (ঐচ্ছিক, বন্ধ) ----------
// স্বয়ংক্রিয় Drive সিঙ্ক এখনো তৈরি হয়নি — ইচ্ছা করেই
// অর্ধেক-লাগানো সাইন-ইন কোড লেখা হয়নি। যা লাগবে:
//  ১. ব্যবহারকারীর নিজের Google অ্যাকাউন্ট + Google Cloud
//     Console-এ নিজের OAuth ক্লায়েন্ট (client ID) —
//     কোনো অ্যাকাউন্ট / ক্লায়েন্ট / ক্রেডেনশিয়াল এই
//     প্রজেক্টে নেই, কোডেও বসানো নেই।
//  ২. Drive API ইন্টিগ্রেশন (googleapis প্যাকেজ,
//     drive.file স্কোপ): একই JSON সিঙ্ক ফাইল Drive-এ
//     আপলোড / ডাউনলোড করা, তারপর নিচের exportSyncFile /
//     importSyncFile-ই মার্জের কাজ করবে — মার্জের নিয়ম
//     বদলাবে না, শুধু ফাইল পৌঁছে দেওয়ার পথ বদলাবে।
//  ৩. googleDriveSyncEnabled = true করা + syncViaGoogleDrive()
//     বাস্তবায়ন করা। আপাতত ফ্ল্যাগটি false, আর মেথডটি
//     UnsupportedError ছোড়ে — ভুল করে চালু হওয়ার পথ নেই।
// আপাতত Drive ব্যবহারের পথ: শেয়ার শিট থেকে ফাইলটি
// নিজের Drive-এ সেভ করা, অন্য ডিভাইসে Drive থেকে
// ডাউনলোড করে "সিঙ্ক ফাইল নিন" — হাতে-কলমে, তবে কাজ করে।

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import '../providers/tracker_provider.dart';

/// সিঙ্কের অবস্থা — স্ক্রিনে চিপ আকারে দেখানো হয়।
enum SyncState {
  /// একবারও সিঙ্ক হয়নি।
  neverSynced,

  /// শেষ সিঙ্কের পর নতুন কিছু নেই (আনুমানিক হিসাবে)।
  upToDate,

  /// শেষ সিঙ্কের পর নতুন রেকর্ড আছে।
  pending,

  /// মীমাংসা হয়নি এমন সংঘাত লগে আছে।
  conflictFound,
}

/// একটি সিঙ্ক ফাইল নেওয়ার (import) ফলাফল — সংখ্যাগুলো
/// স্ক্রিনে সারাংশ হিসেবে দেখানো হয়।
class SyncResult {
  /// অন্য ফাইল থেকে নতুন যোগ হওয়া রেকর্ড।
  final int inserted;

  /// সংঘাতে অন্য ডিভাইসের মান জিতে বসানো রেকর্ড।
  final int updatedFromRemote;

  /// সংঘাতে স্থানীয় মান জিতে রাখা রেকর্ড।
  final int keptLocal;

  /// এই আমদানিতে লেখা সংঘাতের সারি।
  final int conflictsLogged;

  /// অন্য ফাইলে নেই বলে যেমন ছিল তেমন রাখা স্থানীয় রেকর্ড।
  final int localOnlyKept;

  /// দুই দিকেই এক ছিল — কিছু করা হয়নি।
  final int unchanged;

  /// নষ্ট বলে বাদ দেওয়া রেকর্ড (ভুল ফরম্যাট ইত্যাদি)।
  final int skipped;

  /// বাদ দেওয়ার কারণগুলো (খালি থাকলে সব ঠিক ছিল)।
  final List<String> errors;

  const SyncResult({
    this.inserted = 0,
    this.updatedFromRemote = 0,
    this.keptLocal = 0,
    this.conflictsLogged = 0,
    this.localOnlyKept = 0,
    this.unchanged = 0,
    this.skipped = 0,
    this.errors = const [],
  });

  bool get hadConflicts => conflictsLogged > 0;
}

/// একটি এনটিটি-ধরনের মার্জ-বিবরণ: ব্যাকআপ JSON-এর কী,
/// রেকর্ডের পরিচয়, সময়ের ফিল্ড, পার্স/সেভ — সব এক জায়গায়।
class _EntitySync<T> {
  /// exportAll()/ব্যাকআপ JSON-এর কী, যেমন 'incentives'।
  /// sync_conflicts-এ entity_type হিসেবেও এই কী-ই বসে,
  /// যাতে স্ক্রিন বাংলা নামে দেখাতে পারে।
  final String key;

  /// রেকর্ডের পরিচয় — targets-এ 'brandId|month',
  /// partnerSettings-এ partnerId, বাকিদের id।
  final String Function(Map<String, dynamic> json) idOf;

  /// পরিচয়ের ফিল্ডগুলো — বিষয়বস্তুর পার্থক্যে এগুলো
  /// গোনা হয় না (পরিচয় মিলেই মার্জ হচ্ছে)।
  final Set<String> idKeys;

  /// নতুনত্ব বিচারের সময়ের ফিল্ড (JSON কী) — না থাকলে
  /// null (শুধু hash-এ পার্থক্য ধরা হয়, সংঘাতে remote জেতে)।
  final String? timeKey;

  final T Function(Map<String, dynamic> json) parse;
  final Map<String, dynamic> Function(T value) toJson;
  final Future<void> Function(T value) save;

  /// true হলে শুধু যোগ হয়, কখনো ওভাররাইট হয় না
  /// (auditLog, syncConflicts)।
  final bool unionOnly;

  const _EntitySync({
    required this.key,
    required this.idOf,
    required this.idKeys,
    required this.timeKey,
    required this.parse,
    required this.toJson,
    required this.save,
    this.unionOnly = false,
  });
}

class SyncService {
  SyncService._();

  /// শেষ সিঙ্কের সময় — SharedPreferences-এ ISO স্ট্রিং।
  /// null মানে কখনো সিঙ্ক হয়নি।
  static const String _lastSyncKey = 'sync_last_sync_at';

  /// সিঙ্ক ফাইলের appVersion — pubspec.yaml-এর 1.6.0+7 থেকে।
  /// তথ্যমূলক মাত্র (validateBackup এটি যাচাই করে না)।
  /// TrackerProvider.appVersion ('1.6.0')-এর সঙ্গে মিলিয়ে
  /// রাখা হয়েছে — দুটোই একই সংস্করণ দেখায়।
  static const String appVersion = '1.6.0';

  // ---------- Google Drive হুক-পয়েন্ট (ঐচ্ছিক, বন্ধ) ----------
  //
  // README-নোট: স্বয়ংক্রিয় Google Drive সিঙ্কের জন্য
  // ব্যবহারকারীর নিজের Google অ্যাকাউন্ট + Google Cloud
  // Console-এ নিজের OAuth ক্লায়েন্ট (client ID) লাগবে,
  // তারপর googleapis প্যাকেজ দিয়ে Drive API (drive.file
  // স্কোপ) ইন্টিগ্রেশন লিখতে হবে — এই প্রজেক্টে এর
  // কোনোটিই নেই। তৈরি হলে এই একই JSON সিঙ্ক ফাইল
  // Drive-এ আপলোড/ডাউনলোড হবে, আর মার্জ করবে নিচের
  // exportSyncFile/importSyncFile-ই — মার্জের নিয়ম
  // বদলাবে না। কোনো Google সাইন-ইন কোড এখানে নেই।
  /// স্বয়ংক্রিয় Drive সিঙ্ক চালু কি না — আপাতত বন্ধ।
  /// true করার আগে syncViaGoogleDrive() বাস্তবায়ন করতেই হবে।
  static const bool googleDriveSyncEnabled = false;

  /// Drive সিঙ্কের স্টাব — বাস্তবায়ন হয়নি বলে সবসময়
  /// UnsupportedError ছোড়ে। ভুল করে চালু হওয়ার পথ নেই।
  static Future<void> syncViaGoogleDrive() async {
    throw UnsupportedError(
      'Google Drive সিঙ্ক এখনো তৈরি হয়নি — আপাতত '
      '"সিঙ্ক ফাইল পাঠান" দিয়ে ফাইল পাঠিয়ে সিঙ্ক করুন। '
      'Drive সিঙ্কের জন্য ব্যবহারকারীর নিজের Google অ্যাকাউন্ট '
      'ও OAuth ক্লায়েন্ট + Drive API ইন্টিগ্রেশন লাগবে।',
    );
  }

  // ---------- শেষ সিঙ্ক / অপেক্ষমাণ পরিবর্তন ----------

  static Future<DateTime?> lastSyncAt() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastSyncKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static Future<void> _setLastSyncAt(DateTime when) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSyncKey, when.toIso8601String());
  }

  /// সব এনটিটির মার্জ-বিবরণ — import ও pending-গণনা
  /// দুটোতেই একই তালিকা ব্যবহার হয়।
  static List<_EntitySync<dynamic>> _specs() {
    final db = AppDatabase.instance;
    return [
      _EntitySync<BrandTarget>(
        key: 'targets',
        idOf: (j) => '${j['brandId'] ?? ''}|${j['month'] ?? ''}',
        idKeys: const {'brandId', 'month'},
        // কোনো সময়ের ফিল্ড নেই — শুধু hash-এ পার্থক্য।
        timeKey: null,
        parse: BrandTarget.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveTarget(v),
      ),
      _EntitySync<IncentiveRule>(
        key: 'incentives',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: null,
        parse: IncentiveRule.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveIncentive(v),
      ),
      _EntitySync<Claim>(
        key: 'claims',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        // 'date' ক্লেইমের ব্যবসায়িক তারিখ — updated_at নয়,
        // তবু এটিই সেরা উপলভ্য প্রক্সি।
        timeKey: 'date',
        parse: Claim.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveClaim(v),
      ),
      _EntitySync<InstallmentSale>(
        key: 'installmentSales',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'saleDate',
        parse: InstallmentSale.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveSale(v),
      ),
      _EntitySync<StockItem>(
        key: 'stockItems',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'stockInDate',
        parse: StockItem.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveStockItem(v),
      ),
      _EntitySync<SaleRecord>(
        key: 'sales',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'saleDate',
        parse: SaleRecord.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveSaleRecord(v),
      ),
      // মডেলের ডিফল্ট ক্রয়মূল্য (v1.6.0) — ব্যাকআপে
      // (exportAll/importAll) আগেই ছিল, সিঙ্কের মার্জে
      // এনটিটি হিসেবে যোগ হলো। timeKey 'updatedAt' —
      // ModelCost-এ updated_at আছে, তাই নতুন বদল জেতে;
      // পুরোনো ব্যাকআপে কী না থাকলে fromJson ডিফল্ট বসায়।
      _EntitySync<ModelCost>(
        key: 'modelCosts',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'updatedAt',
        parse: ModelCost.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveModelCost(v),
      ),
      _EntitySync<Customer>(
        key: 'customers',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: Customer.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveCustomer(v),
      ),
      _EntitySync<Shop>(
        key: 'shops',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: Shop.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveShop(v),
      ),
      _EntitySync<StaffMember>(
        key: 'staff',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: StaffMember.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveStaff(v),
      ),
      _EntitySync<Retailer>(
        key: 'retailers',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: Retailer.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveRetailer(v),
      ),
      _EntitySync<Policy>(
        key: 'policies',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: Policy.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.savePolicy(v),
      ),
      _EntitySync<CashBookEntry>(
        key: 'cashBookEntries',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: CashBookEntry.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveCashBookEntry(v),
      ),
      _EntitySync<BankAccount>(
        key: 'bankAccounts',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: BankAccount.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveBankAccount(v),
      ),
      _EntitySync<AppUser>(
        key: 'users',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: AppUser.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveUser(v),
      ),
      _EntitySync<PartnerSetting>(
        key: 'partnerSettings',
        idOf: (j) => (j['partnerId'] ?? '').toString(),
        idKeys: const {'partnerId'},
        timeKey: null,
        parse: PartnerSetting.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.savePartnerSetting(v),
      ),
      // লগ — শুধু যোগ হয়, কখনো ওভাররাইট হয় না।
      _EntitySync<AuditLogEntry>(
        key: 'auditLog',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: AuditLogEntry.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveAuditLog(v),
        unionOnly: true,
      ),
      _EntitySync<SyncConflict>(
        key: 'syncConflicts',
        idOf: (j) => (j['id'] ?? '').toString(),
        idKeys: const {'id'},
        timeKey: 'createdAt',
        parse: SyncConflict.fromJson,
        toJson: (v) => v.toJson(),
        save: (v) => db.saveSyncConflict(v),
        unionOnly: true,
      ),
    ];
  }

  /// শেষ সিঙ্কের পর বদলানো (আনুমানিক) রেকর্ডের সংখ্যা।
  ///
  /// আনুমানিক — ফাইলের উপরের ডক দেখুন: updated_at নেই বলে
  /// শুধু সময়ের ফিল্ড (timeKey) দিয়ে নতুন রেকর্ড গোনা হয়;
  /// পুরোনো রেকর্ডের edit, আর targets / incentives /
  /// partnerSettings-এর কোনো বদলই গোনায় আসে না। কখনো
  /// সিঙ্ক না হলে মোট রেকর্ড সংখ্যা ফেরত যায়।
  static Future<int> pendingChangeCount() async {
    final last = await lastSyncAt();
    final local = await AppDatabase.instance.exportAll();
    var count = 0;
    for (final spec in _specs()) {
      for (final record in _asMapList(local[spec.key])) {
        if (last == null) {
          count++;
          continue;
        }
        final t = _parseTime(
          spec.timeKey == null ? null : record[spec.timeKey],
        );
        if (t != null && t.isAfter(last)) count++;
      }
    }
    return count;
  }

  /// সিঙ্কের অবস্থা — শেষ সিঙ্ক, অপেক্ষমাণ গণনা ও
  /// মীমাংসা হয়নি এমন সংঘাত থেকে বের করা হয়।
  static Future<SyncState> syncState() async {
    final last = await lastSyncAt();
    if (last == null) return SyncState.neverSynced;
    final conflicts = await AppDatabase.instance.loadSyncConflicts();
    if (conflicts.any((c) => !c.isResolved)) {
      return SyncState.conflictFound;
    }
    final pending = await pendingChangeCount();
    if (pending > 0) return SyncState.pending;
    return SyncState.upToDate;
  }

  // ---------- সিঙ্ক ফাইল পাঠানো / নেওয়া ----------

  /// বর্তমান ডেটার সিঙ্ক ফাইল তৈরি করে (BackupService-এর
  /// v4 JSON ব্যাকআপ — সিঙ্ক ফাইল আর ব্যাকআপ ফাইল একই
  /// ফরম্যাট)। ফাইলটি backups ফোল্ডারে লেখা হয়; স্ক্রিন
  /// সেটি শেয়ার শিট দিয়ে পাঠায়। সফল হলে শেষ-সিঙ্কের
  /// সময় এখন বসে — ফাইল পাঠানো মানেই এই ডিভাইসের অবস্থা
  /// অন্য ডিভাইসের কাছে পৌঁছে দেওয়া হয়েছে।
  static Future<File> exportSyncFile() async {
    final file = await BackupService.createJsonBackup(appVersion);
    await _setLastSyncAt(DateTime.now());
    return file;
  }

  /// সিঙ্ক ফাইল (BackupService.validateBackup দিয়ে যাচাই করা
  /// v4 ব্যাকআপ JSON) স্থানীয় ডাটাবেজের সঙ্গে মার্জ করে।
  ///
  /// - যাচাইয়ে না গেলে FormatException ছোড়ে — তখন কিছুই
  ///   বদলায় না।
  /// - একটি নষ্ট রেকর্ড পুরো আমদানি আটকায় না — সেটি বাদ
  ///   দিয়ে বাকিগুলো মার্জ হয়, আর কারণ result.errors-এ থাকে।
  /// - স্থানীয় কোনো ডেটা মোছা হয় না (উপরের নিয়ম ২)।
  /// - সফল হলে শেষ-সিঙ্কের সময় এখন বসে। [provider] দিলে
  ///   তার মেমরির তালিকাগুলো ডাটাবেজ থেকে আবার পড়ে নেওয়া
  ///   হয় — নইলে অ্যাপ রিস্টার্ট না হওয়া পর্যন্ত স্ক্রিনে
  ///   পুরোনো তালিকাই দেখাতো (TrackerProvider-এ public
  ///   reload() নেই বলে এখানেই রিফ্রেশ করা হয়)।
  static Future<SyncResult> importSyncFile(
    Map<String, dynamic> json, {
    TrackerProvider? provider,
  }) async {
    final error = BackupService.validateBackup(json);
    if (error != null) throw FormatException(error);
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const FormatException('ব্যাকআপ ফাইলে ডেটা পাওয়া যায়নি।');
    }

    final local = await AppDatabase.instance.exportAll();
    final db = AppDatabase.instance;
    var inserted = 0;
    var updatedFromRemote = 0;
    var keptLocal = 0;
    var conflictsLogged = 0;
    var localOnlyKept = 0;
    var unchanged = 0;
    var skipped = 0;
    final errors = <String>[];

    for (final spec in _specs()) {
      final localList = _asMapList(local[spec.key]);
      final localById = <String, Map<String, dynamic>>{
        for (final r in localList) spec.idOf(r): r,
      };
      final remoteList = _asMapList(data[spec.key]);
      final seenRemoteIds = <String>{};

      for (final rawRemote in remoteList) {
        // নষ্ট রেকর্ড বাদ — পুরো আমদানি আটকাবে না।
        dynamic parsed;
        Map<String, dynamic> remote;
        try {
          parsed = spec.parse(rawRemote);
          remote = spec.toJson(parsed);
        } catch (e) {
          skipped++;
          errors.add('${spec.key}: একটি রেকর্ড পড়া যায়নি ($e)');
          continue;
        }
        final id = spec.idOf(remote);
        if (id.isEmpty) {
          skipped++;
          errors.add('${spec.key}: পরিচয় ছাড়া রেকর্ড বাদ দেওয়া হয়েছে।');
          continue;
        }
        seenRemoteIds.add(id);
        final localRecord = localById[id];

        // ১. নতুন রেকর্ড — যোগ হয়।
        if (localRecord == null) {
          await spec.save(parsed);
          inserted++;
          continue;
        }

        // ৩. বিষয়বস্তু এক — কিছু করা হয় না।
        //    (content hash তুলনা: দুটোই একই toJson থেকে
        //    এসেছে বলে jsonEncode-এর ক্রম একই থাকে।)
        if (_hash(localRecord) == _hash(remote)) {
          unchanged++;
          continue;
        }

        // ৪. সংঘাত — সময় দেখে জয়ী ঠিক হয়।
        final localTime = _parseTime(
          spec.timeKey == null ? null : localRecord[spec.timeKey],
        );
        // সময়ের জন্য কাঁচা remote ম্যাপ দেখা হয় — পার্সের
        // defensive ডিফল্ট (অনুপস্থিত createdAt → এখন) যাতে
        // ভুল করে "নতুন" না দেখায়।
        final remoteTime = _parseTime(
          spec.timeKey == null ? null : rawRemote[spec.timeKey],
        );
        final remoteWins = _decideWinner(
          localTime: localTime,
          remoteTime: remoteTime,
          unionOnly: spec.unionOnly,
        );

        if (spec.unionOnly) {
          // লগ: স্থানীয় সারিই থাকে, সংঘাত শুধু লেখা হয়।
          await _logConflict(
            db: db,
            entityType: spec.key,
            entityId: id,
            fieldName: 'record',
            localValue: _short(localRecord),
            remoteValue: _short(remote),
            chosen: 'local',
          );
          conflictsLogged++;
          keptLocal++;
          continue;
        }

        // আলাদা হওয়া প্রতিটি ফিল্ডের জন্য একটি করে
        // সংঘাতের সারি — হেরে যাওয়া মান লগে থাকে।
        final fields = {...localRecord.keys, ...remote.keys}
          ..removeAll(spec.idKeys);
        for (final field in fields) {
          if (_valueJson(localRecord[field]) ==
              _valueJson(remote[field])) {
            continue;
          }
          await _logConflict(
            db: db,
            entityType: spec.key,
            entityId: id,
            fieldName: field,
            localValue: _short(localRecord[field]),
            remoteValue: _short(remote[field]),
            chosen: remoteWins ? 'remote' : 'local',
          );
          conflictsLogged++;
        }
        if (remoteWins) {
          await spec.save(parsed);
          updatedFromRemote++;
        } else {
          keptLocal++;
        }
      }

      // ২. শুধু এই ফোনে আছে — যেমন আছে তেমন থাকে।
      for (final id in localById.keys) {
        if (!seenRemoteIds.contains(id)) localOnlyKept++;
      }
    }

    await _setLastSyncAt(DateTime.now());
    if (provider != null) await refreshProvider(provider);

    return SyncResult(
      inserted: inserted,
      updatedFromRemote: updatedFromRemote,
      keptLocal: keptLocal,
      conflictsLogged: conflictsLogged,
      localOnlyKept: localOnlyKept,
      unchanged: unchanged,
      skipped: skipped,
      errors: errors,
    );
  }

  /// জয়ী ঠিক করা: নতুন সময় জেতে; সময় সমান, একদিকে
  /// নেই, বা কোনো দিকেই নেই — remote জেতে (tie-break,
  /// যাতে পাঠানো ফাইল আসলেই পৌঁছায়; হেরে যাওয়া মান
  /// সংঘাতের লগে থাকে)। unionOnly এনটিটিতে সবসময়
  /// local জেতে — লগ ওভাররাইট হয় না।
  static bool _decideWinner({
    required DateTime? localTime,
    required DateTime? remoteTime,
    required bool unionOnly,
  }) {
    if (unionOnly) return false;
    if (localTime != null && remoteTime != null) {
      if (localTime.isAfter(remoteTime)) return false;
      return true; // remote নতুন, বা সমান (tie-break)।
    }
    if (remoteTime != null) return true;
    if (localTime != null) return false;
    return true; // দুই দিকেই সময় নেই (tie-break)।
  }

  /// TrackerProvider-এর মেমরির তালিকাগুলো ডাটাবেজ থেকে
  /// আবার পড়ে বসায় (public reload() নেই বলে এখানে)।
  /// টার্গেটের ক্রম provider-এর মতোই ব্র্যান্ড-ক্রমে রাখা হয়।
  static Future<void> refreshProvider(TrackerProvider p) async {
    final db = AppDatabase.instance;
    final brandOrder =
        initialTargets().map((e) => e.brandId).toList();
    final targets = await db.loadTargets();
    targets.sort((a, b) {
      final byBrand = brandOrder
          .indexOf(a.brandId)
          .compareTo(brandOrder.indexOf(b.brandId));
      if (byBrand != 0) return byBrand;
      return a.month.compareTo(b.month);
    });
    p.targets = targets;
    p.incentives = await db.loadIncentives();
    p.claims = await db.loadClaims();
    p.installmentSales = await db.loadSales();
    p.stockItems = await db.loadStockItems();
    p.salesRecords = await db.loadSaleRecords();
    p.customers = await db.loadCustomers();
    p.shops = await db.loadShops();
    p.staff = await db.loadStaff();
    p.retailers = await db.loadRetailers();
    p.policies = await db.loadPolicies();
    p.cashBookEntries = await db.loadCashBookEntries();
    p.bankAccounts = await db.loadBankAccounts();
    p.auditLog = await db.loadAuditLog();
    p.modelCosts = await db.loadModelCosts();
    p.partnerSettings = {
      for (final s in await db.loadPartnerSettings()) s.partnerId: s,
    };
    p.notifyListeners();
  }

  // ---------- ছোট সহায়ক ----------

  static List<Map<String, dynamic>> _asMapList(dynamic value) {
    if (value is! List) return const [];
    final out = <Map<String, dynamic>>[];
    for (final e in value) {
      if (e is Map<String, dynamic>) {
        out.add(e);
      } else if (e is Map) {
        out.add(Map<String, dynamic>.from(e));
      }
    }
    return out;
  }

  static DateTime? _parseTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  /// রেকর্ডের content hash — পার্থক্য ধরার জন্য।
  static String _hash(Map<String, dynamic> record) =>
      sha256.convert(utf8.encode(jsonEncode(record))).toString();

  static String _valueJson(dynamic value) => jsonEncode(value);

  /// লগে বসানোর মতো ছোট স্ট্রিং — লম্বা মান কাটা হয়।
  static String _short(dynamic value) {
    final s = value == null ? '' : value.toString();
    if (s.length <= 200) return s;
    return '${s.substring(0, 200)}…';
  }

  static Future<void> _logConflict({
    required AppDatabase db,
    required String entityType,
    required String entityId,
    required String fieldName,
    required String localValue,
    required String remoteValue,
    required String chosen,
  }) async {
    final now = DateTime.now();
    await db.saveSyncConflict(
      SyncConflict(
        id: newId(),
        entityType: entityType,
        entityId: entityId,
        fieldName: fieldName,
        localValue: localValue,
        remoteValue: remoteValue,
        chosen: chosen,
        resolvedAt: now,
        createdAt: now,
      ),
    );
  }
}
