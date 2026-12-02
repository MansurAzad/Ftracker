import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/app_database.dart';

/// ব্যাকআপ সেবা — একটিমাত্র ডাটাবেজ থেকে পুরো ডেটার ব্যাকআপ:
/// ১. JSON ব্যাকআপ ফাইল: সব টার্গেট, ইনসেনটিভ, ক্লেইম, কিস্তি বিক্রি
///    ও ব্যাংক রিসিট — এই ফাইল দিয়েই রিস্টোর করা যায়।
/// ২. ডাটাবেজ ফাইলের (.db) হুবহু কপি — অতিরিক্ত সুরক্ষা হিসেবে।
/// দুটোই শেয়ার শিট দিয়ে ডাউনলোড / সেভ / পাঠানো যায়
/// (Google Drive, WhatsApp, ইমেইল, ফোনের Downloads ইত্যাদি)।
///
/// ফরম্যাট v5: সব টেবিলের ডেটা (ব্যবহারকারী, ক্যাশ বই,
/// ব্যাংক অ্যাকাউন্ট, সিঙ্ক সংঘাতসহ) + মডেলের ডিফল্ট
/// ক্রয়মূল্য (modelCosts) ও বিক্রির ক্রয়মূল্য (sales-এর
/// costPrice) + data অংশের SHA-256 checksum।
/// backup_records রিস্টোর হয় না — সেটি এই ডিভাইসে তৈরি
/// ব্যাকআপগুলোর মেটাডেটা; ব্যাকআপ ফাইলে সেটি থাকলেও উপেক্ষা
/// করা হয় (লুপ এড়াতে)। v1, v2, v3 ও v4 ব্যাকআপও চলে —
/// সেগুলোতে নতুন অংশ না থাকলে খালি ধরা হয়, checksum না
/// থাকলে checksum যাচাই বাদ যায়।
class BackupService {
  static const String appId = 'firoza_incentive_tracker';
  static const int backupFormatVersion = 5;

  /// [data] অংশের SHA-256 checksum — ফাইল নষ্ট/বদলে গেলে
  /// রিস্টোরের আগেই ধরা পড়ে। jsonEncode-এর আউটপুটই
  /// canonical স্ট্রিং (একই ক্রমে লেখা ও পড়া হয়)।
  static String computeChecksum(Map<String, dynamic> data) =>
      sha256.convert(utf8.encode(jsonEncode(data))).toString();

  static String _stamp([DateTime? now]) =>
      DateFormat('yyyyMMdd_HHmm').format(now ?? DateTime.now());

  /// ব্যাকআপ ফোল্ডার: documents/backups (অ্যাপের ভেতরে তৈরি থাকে)।
  static Future<Directory> backupDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'backups'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// পুরো ডেটা JSON আকারে সাজায় — ফাইলে লেখা ও যাচাই দুটোতেই ব্যবহার হয়।
  static Map<String, dynamic> buildBackupJson(
      Map<String, dynamic> data, String appVersion) {
    final counts = <String, int>{
      for (final e in data.entries)
        e.key: (e.value as List).length,
    };
    return {
      'app': appId,
      'backupFormatVersion': backupFormatVersion,
      'appVersion': appVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'counts': counts,
      'checksum': computeChecksum(data),
      'data': data,
    };
  }

  /// ফাইলটি আসলেই এই অ্যাপের ব্যাকআপ কিনা যাচাই করে।
  /// v1, v2, v3, v4 ও v5 — পাঁচ সংস্করণের ব্যাকআপই চলে (v1-এ স্টক /
  /// বিক্রি / কাস্টমার ছিল না, v2-তে দোকান/স্টাফ/রিটেইলার/
  /// পলিসি/অডিট লগ/SLA ছিল না, v3-তে ব্যবহারকারী/ক্যাশ বই/
  /// ব্যাংক অ্যাকাউন্ট/সিঙ্ক সংঘাত ছিল না, v4-তে মডেলের
  /// ডিফল্ট ক্রয়মূল্য ও বিক্রির ক্রয়মূল্য ছিল না — সেগুলো ঐচ্ছিক)।
  /// checksum থাকলে (v3+) সেটি মিলিয়ে দেখা হয় — না মিললে
  /// ফাইলটি নষ্ট/বদলে গেছে ধরে রিস্টোর আটকে যায়।
  static String? validateBackup(Map<String, dynamic> json) {
    if (json['app'] != appId) return 'এটি এই অ্যাপের ব্যাকআপ ফাইল নয়।';
    final v = json['backupFormatVersion'];
    if (v is! int || v < 1 || v > backupFormatVersion) {
      return 'ব্যাকআপের সংস্করণ মিলছে না — অ্যাপ আপডেট করে আবার চেষ্টা করুন।';
    }
    final data = json['data'];
    if (data is! Map<String, dynamic>) return 'ব্যাকআপ ফাইলে ডেটা পাওয়া যায়নি।';
    for (final key in [
      'targets',
      'incentives',
      'claims',
      'installmentSales',
    ]) {
      if (data[key] is! List) return 'ব্যাকআপ ফাইলে "$key" অংশটি নেই বা নষ্ট।';
    }
    // v2-তে নতুন অংশ — না থাকলে (v1 ব্যাকআপ) চলবে, তবে
    // থাকলে অবশ্যই List হতে হবে।
    for (final key in ['stockItems', 'sales', 'customers']) {
      if (data.containsKey(key) && data[key] is! List) {
        return 'ব্যাকআপ ফাইলে "$key" অংশটি নষ্ট।';
      }
    }
    // v3-তে নতুন অংশ — না থাকলে (v1/v2 ব্যাকআপ) চলবে, তবে
    // থাকলে অবশ্যই List হতে হবে।
    for (final key in [
      'shops',
      'staff',
      'retailers',
      'policies',
      'auditLog',
      'partnerSettings',
    ]) {
      if (data.containsKey(key) && data[key] is! List) {
        return 'ব্যাকআপ ফাইলে "$key" অংশটি নষ্ট।';
      }
    }
    // v4-তে নতুন অংশ — না থাকলে (v1/v2/v3 ব্যাকআপ) চলবে, তবে
    // থাকলে অবশ্যই List হতে হবে।
    for (final key in [
      'users',
      'cashBookEntries',
      'bankAccounts',
      'syncConflicts',
    ]) {
      if (data.containsKey(key) && data[key] is! List) {
        return 'ব্যাকআপ ফাইলে "$key" অংশটি নষ্ট।';
      }
    }
    // v5-তে নতুন অংশ — না থাকলে (v1–v4 ব্যাকআপ) চলবে, তবে
    // থাকলে অবশ্যই List হতে হবে। sales.costPrice বিক্রির
    // রেকর্ডের ভেতরের কী, আলাদা অংশ নয়।
    if (data.containsKey('modelCosts') && data['modelCosts'] is! List) {
      return 'ব্যাকআপ ফাইলে "modelCosts" অংশটি নষ্ট।';
    }
    // v3 checksum — থাকলে মিলতেই হবে; না থাকলে (v1/v2)
    // যাচাই বাদ যায়।
    final checksum = json['checksum'];
    if (checksum is String && checksum.isNotEmpty) {
      if (computeChecksum(data) != checksum) {
        return 'ব্যাকআপ ফাইলের checksum মিলছে না — ফাইলটি নষ্ট বা বদলে গেছে।';
      }
    }
    return null;
  }

  /// JSON ব্যাকআপ ফাইল তৈরি করে (ডাটাবেজ থেকে সরাসরি পড়ে)।
  static Future<File> createJsonBackup(String appVersion) async {
    final data = await AppDatabase.instance.exportAll();
    final json = buildBackupJson(data, appVersion);
    final dir = await backupDir();
    final file = File(p.join(dir.path, 'firoza_backup_${_stamp()}.json'));
    await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(json));
    return file;
  }

  /// ডাটাবেজ ফাইলের হুবহু কপি তৈরি করে ডাউনলোডের জন্য।
  static Future<File> createDatabaseCopy() async {
    final src = await AppDatabase.instance.databaseFile();
    final dir = await backupDir();
    final dest =
        File(p.join(dir.path, 'firoza_database_${_stamp()}.db'));
    return src.copy(dest.path);
  }

  /// CSV ফাইল তৈরি করে (কিস্তি বিক্রির হিসাব, Excel-এ খোলা যায়)।
  static Future<File> createCsvFile(String name, String content) async {
    final dir = await backupDir();
    final file = File(p.join(dir.path, '${name}_${_stamp()}.csv'));
    await file.writeAsString(content);
    return file;
  }

  /// শেয়ার শিট খোলে — সেখান থেকে ডাউনলোড/সেভ/পাঠানো যায়।
  static Future<void> shareFile(File file, {String? text}) async {
    await Share.shareXFiles(
      [XFile(file.path)],
      text: text ?? 'Firoza Enterprise — অ্যাপের ব্যাকআপ ফাইল',
    );
  }

  /// ফোন থেকে ব্যাকআপ JSON ফাইল বেছে নিয়ে পড়ে।
  /// বাতিল করলে null ফেরত দেয়।
  static Future<Map<String, dynamic>?> pickBackupFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.single;
    String content;
    if (picked.bytes != null) {
      content = utf8.decode(picked.bytes!);
    } else if (picked.path != null) {
      content = await File(picked.path!).readAsString();
    } else {
      throw const FormatException('ফাইলটি পড়া যায়নি।');
    }
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ফাইলটি সঠিক ব্যাকআপ ফরম্যাটে নেই।');
    }
    return decoded;
  }
}
