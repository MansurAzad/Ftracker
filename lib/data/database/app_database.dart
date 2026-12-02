import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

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

/// অ্যাপের একমাত্র ডাটাবেজ — সব ডেটা এই একটি SQLite ফাইলে থাকে:
/// `firoza_tracker.db` (অ্যাপের documents ফোল্ডারে)।
///
/// স্কিমা v5 (আগে v4 ছিল):
/// - model_costs          : (ব্র্যান্ড, মডেল)-এর ডিফল্ট ক্রয়মূল্য —
///   v5-তে নতুন, UNIQUE(brand_id, model)।
/// - sales.cost_price     : প্রতি বিক্রির ক্রয়মূল্যের স্ন্যাপশট —
///   v5-তে নতুন, nullable (NULL = অজানা, কখনো ০ নয়)।
/// - (v4-র সব টেবিল আগের মতোই আছে — নিচে দেখুন।)
///
/// মাইগ্রেশন v4 → v5 (onUpgrade): কোনো ডেটা মোছা হয় না —
/// model_costs টেবিল তৈরি হয়, আর sales-এ cost_price কলাম
/// যোগ হয় (NULL — পুরোনো বিক্রির ক্রয়মূল্য অজানাই থাকে)।
///
/// মাইগ্রেশন v3 → v4 (onUpgrade): কোনো ডেটা মোছা হয় না —
/// - brand_targets        : ৮ ব্র্যান্ডের মাসিক টার্গেট ও অর্জন —
///   v2-তে PRIMARY KEY (brand_id, month), অর্থাৎ প্রতি মাসে
///   প্রতি ব্র্যান্ডের আলাদা সারি।
/// - incentive_rules      : রিটেইলার / ব্র্যান্ড শপ / ডিলার ইনসেনটিভ
///   (v3-তে document_path কলাম)
/// - claims               : ইনসেনটিভ ক্লেইম (v2-তে reference_no কলাম,
///   v3-তে document_path কলাম)
/// - installment_sales    : কিস্তিতে বিক্রি (ডাউন পেমেন্টসহ)
///   (v3-তে partner_sla_days ও customer_id কলাম)
/// - settlement_receipts  : পার্টনারের ব্যাংক জমার রিসিট (sale-এর সঙ্গে যুক্ত)
///   (v3-তে fee_amount / fee_reason / bank_matched / clawback কলাম,
///   v4-তে document_path কলাম)
/// - stock_items          : স্টকের মোবাইল (IMEI UNIQUE) — v2-তে নতুন
/// - sales                : বিক্রির রেকর্ড (নগদ / কিস্তি) — v2-তে নতুন
///   (v3-তে shop_id / staff_id / retailer_id / customer_id কলাম)
/// - customers            : ক্রেতা (ফোন UNIQUE) — v2-তে নতুন
/// - shops / staff / retailers : দোকান, স্টাফ ও রিটেইলার — v3-তে নতুন
/// - policies             : প্রতি ব্র্যান্ডের পলিসি রেকর্ড — v3-তে নতুন
/// - audit_log            : তৈরি/বদল/মোছার append-only লগ — v3-তে নতুন
/// - partner_settings     : পার্টনার প্রতি SLA (দিন) — v3-তে নতুন
///   (v4-তে document_path কলাম)
/// - backup_records       : অ্যাপে তৈরি ব্যাকআপের মেটাডেটা — v3-তে নতুন
/// - users                : মাল্টি-ইউজার PIN (ভূমিকাসহ) — v4-তে নতুন
/// - cash_book_entries    : ক্যাশ বইয়ের জমা/খরচ — v4-তে নতুন
/// - bank_accounts        : ব্যাংক অ্যাকাউন্ট — v4-তে নতুন
/// - sync_conflicts       : সিঙ্ক সংঘাতের রেকর্ড — v4-তে নতুন
///
/// মাইগ্রেশন v3 → v4 (onUpgrade): কোনো ডেটা মোছা হয় না —
/// users / cash_book_entries / bank_accounts / sync_conflicts
/// টেবিল তৈরি হয় শুধু। এছাড়া settlement_receipts ও
/// partner_settings-এ document_path কলাম যোগ হয় (P2-5) —
/// পুরোনো সারিতে খালি স্ট্রিং (ডিফল্ট) বসে।
///
/// মাইগ্রেশন v1 → v2 (onUpgrade):
/// 1. brand_targets_v2 বানিয়ে পুরোনো সারিগুলো কপি করা হয় —
///    প্রতিটি পুরোনো সারি (ব্র্যান্ডে একটাই ছিল) চলতি মাসের
///    ('yyyy-MM') সারি হয়ে যায়; পুরোনো ডেটা হারায় না।
/// 2. stock_items / sales / customers টেবিল তৈরি হয়।
/// 3. claims-এ reference_no কলাম যোগ হয় এবং পুরোনো প্রতিটি
///    ক্লেইমে 'FZ-' + id-র প্রথম ৮ অক্ষর (বড় হাতের) বসে।
///
/// মাইগ্রেশন v2 → v3 (onUpgrade): কোনো ডেটা মোছা হয় না —
/// 1. shops / staff / retailers / policies / audit_log /
///    partner_settings / backup_records টেবিল তৈরি হয়।
/// 2. settlement_receipts, installment_sales, claims,
///    incentive_rules ও sales-এ নতুন কলাম যোগ হয় (ডিফল্ট
///    মানসহ — পুরোনো সারি অটুট থাকে)। কলাম আগেই থাকলে
///    (যেমন v1 → v3 সরাসরি আপগ্রেডে sales নতুন করে তৈরি
///    হয়েছে) সেটি বাদ দেওয়া হয়।
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const String fileName = 'firoza_tracker.db';
  static const int schemaVersion = 5;

  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<String> databasePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, fileName);
  }

  Future<File> databaseFile() async => File(await databasePath());

  /// চলতি মাস 'yyyy-MM' ফরম্যাটে (মাইগ্রেশনে পুরোনো সারির মাস হিসেবে)।
  static String _currentMonth() =>
      DateFormat('yyyy-MM').format(DateTime.now());

  /// ক্লেইম id থেকে রেফারেন্স নম্বর: 'FZ-' + প্রথম ৮ অক্ষর, বড় হাতের।
  /// ছোট id হলে '0' দিয়ে ৮ অক্ষর পূর্ণ করা হয়।
  static String referenceNoForId(String id) {
    final clean = id.replaceAll('-', '').toUpperCase();
    final head =
        clean.length >= 8 ? clean.substring(0, 8) : clean.padRight(8, '0');
    return 'FZ-$head';
  }

  Future<Database> _open() async {
    final path = await databasePath();
    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async {
        // ফরেন কী (যেমন settlement_receipts → installment_sales)
        // সত্যিই কার্যকর করতে হবে।
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createV5Schema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _migrateV1ToV2(db);
        }
        if (oldVersion < 3) {
          await _migrateV2ToV3(db);
        }
        if (oldVersion < 4) {
          await _migrateV3ToV4(db);
        }
        if (oldVersion < 5) {
          await _migrateV4ToV5(db);
        }
      },
    );
  }

  /// v5 স্কিমা সরাসরি তৈরি (নতুন ইনস্টলের জন্য)।
  /// v4-র সব টেবিল + v5-র নতুন টেবিল/কলাম — একসঙ্গে।
  static Future<void> _createV5Schema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE brand_targets(
        brand_id TEXT NOT NULL,
        month TEXT NOT NULL,
        target_qty INTEGER NOT NULL DEFAULT 0,
        achieved_qty INTEGER NOT NULL DEFAULT 0,
        target_amount REAL NOT NULL DEFAULT 0,
        achieved_amount REAL NOT NULL DEFAULT 0,
        PRIMARY KEY (brand_id, month)
      )''');
    await db.execute('''
      CREATE TABLE incentive_rules(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        amount_per_unit REAL NOT NULL DEFAULT 0,
        period TEXT NOT NULL DEFAULT '',
        policy_note TEXT NOT NULL DEFAULT '',
        document_path TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE claims(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL,
        date TEXT NOT NULL,
        reference_no TEXT NOT NULL DEFAULT '',
        document_path TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE installment_sales(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        partner_id TEXT NOT NULL,
        custom_partner_name TEXT NOT NULL DEFAULT '',
        customer_name TEXT NOT NULL DEFAULT '',
        customer_phone TEXT NOT NULL DEFAULT '',
        model TEXT NOT NULL DEFAULT '',
        imei TEXT NOT NULL DEFAULT '',
        sale_date TEXT NOT NULL,
        cash_price REAL NOT NULL DEFAULT 0,
        emi_price REAL NOT NULL DEFAULT 0,
        down_payment REAL NOT NULL DEFAULT 0,
        down_payment_method TEXT NOT NULL DEFAULT '',
        tenure_months INTEGER NOT NULL DEFAULT 6,
        partner_application_id TEXT NOT NULL DEFAULT '',
        expected_settlement_date TEXT,
        note TEXT NOT NULL DEFAULT '',
        partner_sla_days INTEGER,
        customer_id TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE settlement_receipts(
        id TEXT PRIMARY KEY,
        sale_id TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        date TEXT NOT NULL,
        bank_reference TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        fee_amount REAL NOT NULL DEFAULT 0,
        fee_reason TEXT NOT NULL DEFAULT '',
        bank_matched INTEGER NOT NULL DEFAULT 0,
        clawback INTEGER NOT NULL DEFAULT 0,
        document_path TEXT NOT NULL DEFAULT '',
        FOREIGN KEY(sale_id) REFERENCES installment_sales(id)
          ON DELETE CASCADE
      )''');
    await _createNewTables(db);
    await _createV3Tables(db);
    await _createV4Tables(db);
    await _createV5Tables(db);
  }

  /// v5-তে নতুন টেবিল (onCreate ও মাইগ্রেশন — দুই জায়গাতেই)।
  /// model_costs: (ব্র্যান্ড, মডেল)-এর ডিফল্ট ক্রয়মূল্য —
  /// এক জোড়ায় একটাই সারি (UNIQUE)।
  static Future<void> _createV5Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS model_costs(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        model TEXT NOT NULL DEFAULT '',
        default_cost REAL NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(brand_id, model)
      )''');
  }

  /// মাইগ্রেশন v4 → v5 — কোনো ডেটা মোছা হয় না।
  /// model_costs টেবিল তৈরি হয়, আর sales-এ cost_price
  /// কলাম যোগ হয় (nullable — পুরোনো বিক্রির ক্রয়মূল্য
  /// অজানা, NULL-ই থাকে; কখনো ০ বসানো হয় না)।
  static Future<void> _migrateV4ToV5(Database db) async {
    await _createV5Tables(db);
    await _addColumnIfMissing(db, 'sales', 'cost_price REAL');
  }

  /// v4-তে নতুন চার টেবিল (onCreate ও মাইগ্রেশন — দুই জায়গাতেই)।
  static Future<void> _createV4Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'staff',
        pin_hash TEXT NOT NULL DEFAULT '',
        pin_salt TEXT NOT NULL DEFAULT '',
        shop_id TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_book_entries(
        id TEXT PRIMARY KEY,
        entry_date TEXT NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'other',
        amount INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        is_bank_deposit INTEGER NOT NULL DEFAULT 0,
        linked_sale_id TEXT,
        linked_receipt_id TEXT,
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bank_accounts(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        bank_name TEXT NOT NULL DEFAULT '',
        account_no TEXT NOT NULL DEFAULT '',
        opening_balance INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_conflicts(
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL DEFAULT '',
        field_name TEXT NOT NULL DEFAULT '',
        local_value TEXT NOT NULL DEFAULT '',
        remote_value TEXT NOT NULL DEFAULT '',
        chosen TEXT,
        resolved_at TEXT,
        created_at TEXT NOT NULL
      )''');
  }

  /// মাইগ্রেশন v3 → v4 — কোনো ডেটা মোছা হয় না।
  /// শুধু নতুন চার টেবিল তৈরি হয়, আর settlement_receipts ও
  /// partner_settings-এ document_path কলাম যোগ হয় (P2-5)।
  /// কলাম আগেই থাকলে (যেমন v4 স্কিমা থেকে আবার মাইগ্রেট
  /// হলে) _addColumnIfMissing সেটি বাদ দেয়।
  static Future<void> _migrateV3ToV4(Database db) async {
    await _createV4Tables(db);
    await _addColumnIfMissing(db, 'settlement_receipts',
        "document_path TEXT NOT NULL DEFAULT ''");
    await _addColumnIfMissing(db, 'partner_settings',
        "document_path TEXT NOT NULL DEFAULT ''");
  }

  /// v3-তে নতুন সাত টেবিল (onCreate ও মাইগ্রেশন — দুই জায়গাতেই)।
  static Future<void> _createV3Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS shops(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        brand_id TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS staff(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        shop_id TEXT NOT NULL DEFAULT '',
        role TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS retailers(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        shop TEXT NOT NULL DEFAULT '',
        area TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS policies(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL DEFAULT '',
        effective_from TEXT,
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_log(
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL DEFAULT '',
        action TEXT NOT NULL,
        actor TEXT NOT NULL DEFAULT 'manager',
        detail TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS partner_settings(
        partner_id TEXT PRIMARY KEY,
        sla_days INTEGER,
        note TEXT NOT NULL DEFAULT '',
        document_path TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS backup_records(
        id TEXT PRIMARY KEY,
        file_name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        record_count INTEGER NOT NULL DEFAULT 0,
        format_version INTEGER NOT NULL DEFAULT 5,
        checksum TEXT NOT NULL DEFAULT ''
      )''');
  }

  /// মাইগ্রেশন v2 → v3 — কোনো ডেটা মোছা হয় না।
  /// নতুন টেবিল তৈরি + নতুন কলাম যোগ (ডিফল্ট মানসহ)।
  static Future<void> _migrateV2ToV3(Database db) async {
    await _createV3Tables(db);

    // settlement_receipts: ফি / ব্যাংক মিল / ক্লব্যাক।
    await _addColumnIfMissing(db, 'settlement_receipts',
        'fee_amount REAL NOT NULL DEFAULT 0');
    await _addColumnIfMissing(db, 'settlement_receipts',
        "fee_reason TEXT NOT NULL DEFAULT ''");
    await _addColumnIfMissing(db, 'settlement_receipts',
        'bank_matched INTEGER NOT NULL DEFAULT 0');
    await _addColumnIfMissing(db, 'settlement_receipts',
        'clawback INTEGER NOT NULL DEFAULT 0');
    // installment_sales: SLA দিন (nullable — বানানো মান নয়)
    // ও কাস্টমারের সঙ্গে যুক্তি।
    await _addColumnIfMissing(
        db, 'installment_sales', 'partner_sla_days INTEGER');
    await _addColumnIfMissing(db, 'installment_sales',
        "customer_id TEXT NOT NULL DEFAULT ''");
    // claims / incentive_rules: ডকুমেন্টের পথ।
    await _addColumnIfMissing(
        db, 'claims', "document_path TEXT NOT NULL DEFAULT ''");
    await _addColumnIfMissing(db, 'incentive_rules',
        "document_path TEXT NOT NULL DEFAULT ''");
    // sales: দোকান / স্টাফ / রিটেইলার / কাস্টমারের সঙ্গে যুক্তি।
    await _addColumnIfMissing(
        db, 'sales', "shop_id TEXT NOT NULL DEFAULT ''");
    await _addColumnIfMissing(
        db, 'sales', "staff_id TEXT NOT NULL DEFAULT ''");
    await _addColumnIfMissing(
        db, 'sales', "retailer_id TEXT NOT NULL DEFAULT ''");
    await _addColumnIfMissing(
        db, 'sales', "customer_id TEXT NOT NULL DEFAULT ''");
  }

  /// [table]-এ [columnDef]-এর কলাম না থাকলে যোগ করে; থাকলে
  /// কিছু করে না। v1 → v3 সরাসরি আপগ্রেডে sales টেবিল
  /// নতুন করে তৈরি হয় (তাতে v3 কলাম আগেই থাকে) — তখন
  /// ALTER করলে 'duplicate column' হতো, তাই এই যাচাই।
  static Future<void> _addColumnIfMissing(
      DatabaseExecutor db, String table, String columnDef) async {
    final column = columnDef.split(' ').first;
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final exists =
        info.any((row) => (row['name'] as String?) == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnDef');
    }
  }

  /// v2-তে নতুন তিন টেবিল (onCreate ও মাইগ্রেশন — দুই জায়গাতেই)।
  static Future<void> _createNewTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE stock_items(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        model TEXT NOT NULL DEFAULT '',
        imei TEXT NOT NULL UNIQUE,
        cost REAL NOT NULL DEFAULT 0,
        supplier TEXT NOT NULL DEFAULT '',
        stock_in_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'in_stock',
        sale_id TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE sales(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        model TEXT NOT NULL DEFAULT '',
        imei TEXT NOT NULL DEFAULT '',
        customer_name TEXT NOT NULL DEFAULT '',
        customer_phone TEXT NOT NULL DEFAULT '',
        sale_date TEXT NOT NULL,
        sale_type TEXT NOT NULL DEFAULT 'cash',
        total_price REAL NOT NULL DEFAULT 0,
        amount_paid REAL NOT NULL DEFAULT 0,
        partner_id TEXT NOT NULL DEFAULT '',
        installment_sale_id TEXT NOT NULL DEFAULT '',
        stock_item_id TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        shop_id TEXT NOT NULL DEFAULT '',
        staff_id TEXT NOT NULL DEFAULT '',
        retailer_id TEXT NOT NULL DEFAULT '',
        customer_id TEXT NOT NULL DEFAULT '',
        cost_price REAL
      )''');
    await db.execute('''
      CREATE TABLE customers(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL UNIQUE,
        nid TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');
  }

  /// মাইগ্রেশন v1 → v2। ধাপ:
  /// 1. brand_targets_v2 (composite PK) বানিয়ে পুরোনো সারি কপি —
  ///    month = চলতি মাস ('yyyy-MM'), পুরোনো ডেটা অটুট থাকে।
  /// 2. পুরোনো টেবিল মুছে নতুন নামে আনা।
  /// 3. stock_items / sales / customers তৈরি।
  /// 4. claims-এ reference_no কলাম যোগ ও পুরোনো ক্লেইমে ব্যাকফিল।
  static Future<void> _migrateV1ToV2(Database db) async {
    final month = _currentMonth();
    await db.execute('''
      CREATE TABLE brand_targets_v2(
        brand_id TEXT NOT NULL,
        month TEXT NOT NULL,
        target_qty INTEGER NOT NULL DEFAULT 0,
        achieved_qty INTEGER NOT NULL DEFAULT 0,
        target_amount REAL NOT NULL DEFAULT 0,
        achieved_amount REAL NOT NULL DEFAULT 0,
        PRIMARY KEY (brand_id, month)
      )''');
    await db.execute('''
      INSERT INTO brand_targets_v2
        (brand_id, month, target_qty, achieved_qty,
         target_amount, achieved_amount)
      SELECT brand_id, ?, target_qty, achieved_qty,
             target_amount, achieved_amount
      FROM brand_targets
    ''', [month]);
    await db.execute('DROP TABLE brand_targets');
    await db.execute('ALTER TABLE brand_targets_v2 RENAME TO brand_targets');

    await _createNewTables(db);

    await db.execute(
        "ALTER TABLE claims ADD COLUMN reference_no TEXT NOT NULL DEFAULT ''");
    // পুরোনো ক্লেইমে রেফারেন্স নম্বর বসানো (Dart-এ হিসাব করে)।
    final claimRows = await db.query('claims', columns: ['id']);
    for (final row in claimRows) {
      final id = row['id'] as String;
      await db.update(
        'claims',
        {'reference_no': referenceNoForId(id)},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  // ---------- টার্গেট ----------
  Future<List<BrandTarget>> loadTargets() async {
    final db = await database;
    final rows = await db.query('brand_targets');
    return rows
        .map((r) => BrandTarget(
              brandId: r['brand_id'] as String,
              targetQty: (r['target_qty'] as num).toInt(),
              achievedQty: (r['achieved_qty'] as num).toInt(),
              targetAmount: (r['target_amount'] as num).toDouble(),
              achievedAmount: (r['achieved_amount'] as num).toDouble(),
              month: (r['month'] as String?) ?? '',
            ))
        .toList();
  }

  /// (brand_id, month) জোড়া ধরে সেভ করে। month খালি থাকলে
  /// চলতি মাস ধরা হয়।
  Future<void> saveTarget(BrandTarget t) async {
    final db = await database;
    final month = t.month.isEmpty ? _currentMonth() : t.month;
    await db.insert(
      'brand_targets',
      {
        'brand_id': t.brandId,
        'target_qty': t.targetQty,
        'achieved_qty': t.achievedQty,
        'target_amount': t.targetAmount,
        'achieved_amount': t.achievedAmount,
        'month': month,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------- ইনসেনটিভ ----------
  Future<List<IncentiveRule>> loadIncentives() async {
    final db = await database;
    final rows = await db.query('incentive_rules');
    return rows
        .map((r) => IncentiveRule.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'title': r['title'],
              'type': r['type'],
              'amountPerUnit': r['amount_per_unit'],
              'period': r['period'],
              'policyNote': r['policy_note'],
              'documentPath': r['document_path'],
            }))
        .toList();
  }

  Future<void> saveIncentive(IncentiveRule r) async {
    final db = await database;
    await db.insert(
      'incentive_rules',
      {
        'id': r.id,
        'brand_id': r.brandId,
        'title': r.title,
        'type': r.type.name,
        'amount_per_unit': r.amountPerUnit,
        'period': r.period,
        'policy_note': r.policyNote,
        'document_path': r.documentPath,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteIncentive(String id) async {
    final db = await database;
    await db.delete('incentive_rules', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- ক্লেইম ----------
  Future<List<Claim>> loadClaims() async {
    final db = await database;
    final rows = await db.query('claims', orderBy: 'date DESC');
    return rows
        .map((r) => Claim.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'title': r['title'],
              'amount': r['amount'],
              'status': r['status'],
              'date': r['date'],
              'referenceNo': r['reference_no'],
              'documentPath': r['document_path'],
            }))
        .toList();
  }

  Future<void> saveClaim(Claim c) async {
    final db = await database;
    final referenceNo =
        c.referenceNo.isEmpty ? referenceNoForId(c.id) : c.referenceNo;
    await db.insert(
      'claims',
      {
        'id': c.id,
        'brand_id': c.brandId,
        'title': c.title,
        'amount': c.amount,
        'status': c.status.name,
        'date': c.date.toIso8601String(),
        'reference_no': referenceNo,
        'document_path': c.documentPath,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteClaim(String id) async {
    final db = await database;
    await db.delete('claims', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- কিস্তি বিক্রি ও রিসিট ----------
  Map<String, Object?> _saleRow(InstallmentSale s) => {
        'id': s.id,
        'brand_id': s.brandId,
        'partner_id': s.partnerId,
        'custom_partner_name': s.customPartnerName,
        'customer_name': s.customerName,
        'customer_phone': s.customerPhone,
        'model': s.model,
        'imei': s.imei,
        'sale_date': s.saleDate.toIso8601String(),
        'cash_price': s.cashPrice,
        'emi_price': s.emiPrice,
        'down_payment': s.downPayment,
        'down_payment_method': s.downPaymentMethod,
        'tenure_months': s.tenureMonths,
        'partner_application_id': s.partnerApplicationId,
        'expected_settlement_date':
            s.expectedSettlementDate?.toIso8601String(),
        'note': s.note,
        'partner_sla_days': s.partnerSlaDays,
        'customer_id': s.customerId,
      };

  Future<List<InstallmentSale>> loadSales() async {
    final db = await database;
    final saleRows =
        await db.query('installment_sales', orderBy: 'sale_date DESC');
    final receiptRows = await db.query('settlement_receipts');
    final bySale = <String, List<SettlementReceipt>>{};
    for (final r in receiptRows) {
      bySale.putIfAbsent(r['sale_id'] as String, () => []).add(
            SettlementReceipt(
              id: r['id'] as String,
              amount: (r['amount'] as num).toDouble(),
              date: DateTime.parse(r['date'] as String),
              bankReference: r['bank_reference'] as String,
              note: r['note'] as String,
              feeAmount: (r['fee_amount'] as num?)?.toDouble() ?? 0,
              feeReason: (r['fee_reason'] as String?) ?? '',
              bankMatched: ((r['bank_matched'] as num?) ?? 0) != 0,
              clawback: ((r['clawback'] as num?) ?? 0) != 0,
              documentPath: (r['document_path'] as String?) ?? '',
            ),
          );
    }
    return saleRows
        .map((r) => InstallmentSale.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'partnerId': r['partner_id'],
              'customPartnerName': r['custom_partner_name'],
              'customerName': r['customer_name'],
              'customerPhone': r['customer_phone'],
              'model': r['model'],
              'imei': r['imei'],
              'saleDate': r['sale_date'],
              'cashPrice': r['cash_price'],
              'emiPrice': r['emi_price'],
              'downPayment': r['down_payment'],
              'downPaymentMethod': r['down_payment_method'],
              'tenureMonths': r['tenure_months'],
              'partnerApplicationId': r['partner_application_id'],
              'expectedSettlementDate': r['expected_settlement_date'],
              'receipts': (bySale[r['id']] ?? [])
                  .map((e) => e.toJson())
                  .toList(),
              'note': r['note'],
              'partnerSlaDays': r['partner_sla_days'],
              'customerId': r['customer_id'],
            }))
        .toList();
  }

  /// একটি বিক্রি ও তার সব রিসিট একসঙ্গে সেভ করে (আপডেট হলেও)।
  Future<void> saveSale(InstallmentSale s) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('installment_sales', _saleRow(s),
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('settlement_receipts',
          where: 'sale_id = ?', whereArgs: [s.id]);
      for (final r in s.receipts) {
        await txn.insert('settlement_receipts', {
          'id': r.id,
          'sale_id': s.id,
          'amount': r.amount,
          'date': r.date.toIso8601String(),
          'bank_reference': r.bankReference,
          'note': r.note,
          'fee_amount': r.feeAmount,
          'fee_reason': r.feeReason,
          'bank_matched': r.bankMatched ? 1 : 0,
          'clawback': r.clawback ? 1 : 0,
          'document_path': r.documentPath,
        });
      }
    });
  }

  Future<void> deleteSale(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('settlement_receipts',
          where: 'sale_id = ?', whereArgs: [id]);
      await txn
          .delete('installment_sales', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------- স্টক ----------
  Map<String, Object?> _stockRow(StockItem s) => {
        'id': s.id,
        'brand_id': s.brandId,
        'model': s.model,
        'imei': s.imei,
        'cost': s.cost,
        'supplier': s.supplier,
        'stock_in_date': s.stockInDate.toIso8601String(),
        'status': s.status.name,
        'sale_id': s.saleId,
      };

  Future<List<StockItem>> loadStockItems() async {
    final db = await database;
    final rows =
        await db.query('stock_items', orderBy: 'stock_in_date DESC');
    return rows
        .map((r) => StockItem.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'model': r['model'],
              'imei': r['imei'],
              'cost': r['cost'],
              'supplier': r['supplier'],
              'stockInDate': r['stock_in_date'],
              'status': r['status'],
              'saleId': r['sale_id'],
            }))
        .toList();
  }

  Future<void> saveStockItem(StockItem s) async {
    final db = await database;
    await db.insert('stock_items', _stockRow(s),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteStockItem(String id) async {
    final db = await database;
    await db.delete('stock_items', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- বিক্রির রেকর্ড (নগদ / কিস্তি) ----------
  Map<String, Object?> _saleRecordRow(SaleRecord s) => {
        'id': s.id,
        'brand_id': s.brandId,
        'model': s.model,
        'imei': s.imei,
        'customer_name': s.customerName,
        'customer_phone': s.customerPhone,
        'sale_date': s.saleDate.toIso8601String(),
        'sale_type': s.saleType.name,
        'total_price': s.totalPrice,
        'amount_paid': s.amountPaid,
        'partner_id': s.partnerId,
        'installment_sale_id': s.installmentSaleId,
        'stock_item_id': s.stockItemId,
        'note': s.note,
        'shop_id': s.shopId,
        'staff_id': s.staffId,
        'retailer_id': s.retailerId,
        'customer_id': s.customerId,
        'cost_price': s.costPrice,
      };

  /// দ্রষ্টব্য: loadSales() কিস্তি-বিক্রি (InstallmentSale) পড়ে;
  /// বিক্রির রেকর্ড (SaleRecord) পড়ে loadSaleRecords()।
  Future<List<SaleRecord>> loadSaleRecords() async {
    final db = await database;
    final rows = await db.query('sales', orderBy: 'sale_date DESC');
    return rows
        .map((r) => SaleRecord.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'model': r['model'],
              'imei': r['imei'],
              'customerName': r['customer_name'],
              'customerPhone': r['customer_phone'],
              'saleDate': r['sale_date'],
              'saleType': r['sale_type'],
              'totalPrice': r['total_price'],
              'amountPaid': r['amount_paid'],
              'partnerId': r['partner_id'],
              'installmentSaleId': r['installment_sale_id'],
              'stockItemId': r['stock_item_id'],
              'note': r['note'],
              'shopId': r['shop_id'],
              'staffId': r['staff_id'],
              'retailerId': r['retailer_id'],
              'customerId': r['customer_id'],
              // NULL / ০ / ঋণাত্মক → null (অজানা); fromJson-ই এই নিয়ম মানে।
              'costPrice': (r['cost_price'] as num?)?.toDouble(),
            }))
        .toList();
  }

  Future<void> saveSaleRecord(SaleRecord s) async {
    final db = await database;
    await db.insert('sales', _saleRecordRow(s),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteSaleRecord(String id) async {
    final db = await database;
    await db.delete('sales', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- মডেলের ডিফল্ট ক্রয়মূল্য (v5) ----------
  Future<List<ModelCost>> loadModelCosts() async {
    final db = await database;
    final rows = await db.query('model_costs', orderBy: 'brand_id ASC, model ASC');
    return rows
        .map((r) => ModelCost.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'model': r['model'],
              'defaultCost': r['default_cost'],
              'updatedAt': r['updated_at'],
            }))
        .toList();
  }

  /// (brand_id, model) UNIQUE — একই জোড়ায় আবার সেভ করলে
  /// পুরোনো সারিটি বদলে যায় (id একই থাকলে replace, নতুন
  /// id হলে পুরোনো সারিটি মুছে নতুনটি বসে)।
  Future<void> saveModelCost(ModelCost c) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('model_costs',
          where: 'brand_id = ? AND model = ?',
          whereArgs: [c.brandId, c.model]);
      await txn.insert(
        'model_costs',
        {
          'id': c.id,
          'brand_id': c.brandId,
          'model': c.model,
          'default_cost': c.defaultCost,
          'updated_at': c.updatedAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> deleteModelCost(String id) async {
    final db = await database;
    await db.delete('model_costs', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- কাস্টমার ----------
  Future<List<Customer>> loadCustomers() async {
    final db = await database;
    final rows = await db.query('customers', orderBy: 'created_at DESC');
    return rows
        .map((r) => Customer.fromJson({
              'id': r['id'],
              'name': r['name'],
              'phone': r['phone'],
              'nid': r['nid'],
              'createdAt': r['created_at'],
            }))
        .toList();
  }

  /// ফোন নম্বর UNIQUE — একই ফোনে আবার সেভ করলে আপডেট হয়।
  /// (provider-এর upsert এই নীতিতেই চলে।)
  Future<void> saveCustomer(Customer c) async {
    final db = await database;
    await db.insert(
      'customers',
      {
        'id': c.id,
        'name': c.name,
        'phone': c.phone,
        'nid': c.nid,
        'created_at': c.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCustomer(String id) async {
    final db = await database;
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- দোকান ----------
  Future<List<Shop>> loadShops() async {
    final db = await database;
    final rows = await db.query('shops', orderBy: 'name ASC');
    return rows
        .map((r) => Shop.fromJson({
              'id': r['id'],
              'name': r['name'],
              'brandId': r['brand_id'],
              'address': r['address'],
              'phone': r['phone'],
              'createdAt': r['created_at'],
            }))
        .toList();
  }

  Future<void> saveShop(Shop s) async {
    final db = await database;
    await db.insert(
      'shops',
      {
        'id': s.id,
        'name': s.name,
        'brand_id': s.brandId,
        'address': s.address,
        'phone': s.phone,
        'created_at': s.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteShop(String id) async {
    final db = await database;
    await db.delete('shops', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- স্টাফ ----------
  Future<List<StaffMember>> loadStaff() async {
    final db = await database;
    final rows = await db.query('staff', orderBy: 'name ASC');
    return rows
        .map((r) => StaffMember.fromJson({
              'id': r['id'],
              'name': r['name'],
              'phone': r['phone'],
              'shopId': r['shop_id'],
              'role': r['role'],
              'createdAt': r['created_at'],
            }))
        .toList();
  }

  Future<void> saveStaff(StaffMember s) async {
    final db = await database;
    await db.insert(
      'staff',
      {
        'id': s.id,
        'name': s.name,
        'phone': s.phone,
        'shop_id': s.shopId,
        'role': s.role,
        'created_at': s.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteStaff(String id) async {
    final db = await database;
    await db.delete('staff', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- রিটেইলার ----------
  Future<List<Retailer>> loadRetailers() async {
    final db = await database;
    final rows = await db.query('retailers', orderBy: 'name ASC');
    return rows
        .map((r) => Retailer.fromJson({
              'id': r['id'],
              'name': r['name'],
              'phone': r['phone'],
              'shop': r['shop'],
              'area': r['area'],
              'createdAt': r['created_at'],
            }))
        .toList();
  }

  Future<void> saveRetailer(Retailer r) async {
    final db = await database;
    await db.insert(
      'retailers',
      {
        'id': r.id,
        'name': r.name,
        'phone': r.phone,
        'shop': r.shop,
        'area': r.area,
        'created_at': r.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteRetailer(String id) async {
    final db = await database;
    await db.delete('retailers', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- ব্র্যান্ড পলিসি ----------
  Future<List<Policy>> loadPolicies() async {
    final db = await database;
    final rows = await db.query('policies', orderBy: 'created_at DESC');
    return rows
        .map((r) => Policy.fromJson({
              'id': r['id'],
              'brandId': r['brand_id'],
              'title': r['title'],
              'body': r['body'],
              'effectiveFrom': r['effective_from'],
              'createdAt': r['created_at'],
            }))
        .toList();
  }

  Future<void> savePolicy(Policy p) async {
    final db = await database;
    await db.insert(
      'policies',
      {
        'id': p.id,
        'brand_id': p.brandId,
        'title': p.title,
        'body': p.body,
        'effective_from': p.effectiveFrom?.toIso8601String(),
        'created_at': p.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deletePolicy(String id) async {
    final db = await database;
    await db.delete('policies', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- অডিট লগ (append-only) ----------
  /// নতুন সারি আগে — [limit] ডিফল্ট ২০০।
  Future<List<AuditLogEntry>> loadAuditLog({int limit = 200}) async {
    final db = await database;
    final rows = await db.query('audit_log',
        orderBy: 'created_at DESC', limit: limit);
    return rows
        .map((r) => AuditLogEntry.fromJson({
              'id': r['id'],
              'entityType': r['entity_type'],
              'entityId': r['entity_id'],
              'action': r['action'],
              'actor': r['actor'],
              'detail': r['detail'],
              'createdAt': r['created_at'],
            }))
        .toList();
  }

  Future<void> saveAuditLog(AuditLogEntry e) async {
    final db = await database;
    await db.insert(
      'audit_log',
      {
        'id': e.id,
        'entity_type': e.entityType,
        'entity_id': e.entityId,
        'action': e.action,
        'actor': e.actor,
        'detail': e.detail,
        'created_at': e.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAuditLog(String id) async {
    final db = await database;
    await db.delete('audit_log', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- পার্টনার SLA সেটিং ----------
  Future<List<PartnerSetting>> loadPartnerSettings() async {
    final db = await database;
    final rows = await db.query('partner_settings');
    return rows
        .map((r) => PartnerSetting.fromJson({
              'partnerId': r['partner_id'],
              'slaDays': r['sla_days'],
              'note': r['note'],
              'documentPath': (r['document_path'] as String?) ?? '',
            }))
        .toList();
  }

  Future<void> savePartnerSetting(PartnerSetting s) async {
    final db = await database;
    await db.insert(
      'partner_settings',
      {
        'partner_id': s.partnerId,
        'sla_days': s.slaDays,
        'note': s.note,
        'document_path': s.documentPath,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deletePartnerSetting(String partnerId) async {
    final db = await database;
    await db.delete('partner_settings',
        where: 'partner_id = ?', whereArgs: [partnerId]);
  }

  // ---------- ব্যাকআপ রেকর্ড (মেটাডেটা) ----------
  Future<List<BackupRecord>> loadBackupRecords() async {
    final db = await database;
    final rows =
        await db.query('backup_records', orderBy: 'created_at DESC');
    return rows
        .map((r) => BackupRecord.fromJson({
              'id': r['id'],
              'fileName': r['file_name'],
              'createdAt': r['created_at'],
              'sizeBytes': r['size_bytes'],
              'recordCount': r['record_count'],
              'formatVersion': r['format_version'],
              'checksum': r['checksum'],
            }))
        .toList();
  }

  Future<void> saveBackupRecord(BackupRecord r) async {
    final db = await database;
    await db.insert(
      'backup_records',
      {
        'id': r.id,
        'file_name': r.fileName,
        'created_at': r.createdAt.toIso8601String(),
        'size_bytes': r.sizeBytes,
        'record_count': r.recordCount,
        'format_version': r.formatVersion,
        'checksum': r.checksum,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBackupRecord(String id) async {
    final db = await database;
    await db.delete('backup_records', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- ব্যবহারকারী (মাল্টি-ইউজার PIN) ----------
  Future<List<AppUser>> loadUsers() async {
    final db = await database;
    final rows = await db.query('users', orderBy: 'created_at ASC');
    return rows.map((r) => AppUser.fromMap(r)).toList();
  }

  Future<void> saveUser(AppUser u) async {
    final db = await database;
    await db.insert('users', u.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteUser(String id) async {
    final db = await database;
    await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- ক্যাশ বই ----------
  Future<List<CashBookEntry>> loadCashBookEntries() async {
    final db = await database;
    final rows = await db.query('cash_book_entries',
        orderBy: 'entry_date DESC, created_at DESC');
    return rows.map((r) => CashBookEntry.fromMap(r)).toList();
  }

  Future<void> saveCashBookEntry(CashBookEntry e) async {
    final db = await database;
    await db.insert('cash_book_entries', e.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteCashBookEntry(String id) async {
    final db = await database;
    await db.delete('cash_book_entries',
        where: 'id = ?', whereArgs: [id]);
  }

  // ---------- ব্যাংক অ্যাকাউন্ট ----------
  Future<List<BankAccount>> loadBankAccounts() async {
    final db = await database;
    final rows =
        await db.query('bank_accounts', orderBy: 'name ASC');
    return rows.map((r) => BankAccount.fromMap(r)).toList();
  }

  Future<void> saveBankAccount(BankAccount a) async {
    final db = await database;
    await db.insert('bank_accounts', a.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteBankAccount(String id) async {
    final db = await database;
    await db.delete('bank_accounts', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- সিঙ্ক সংঘাত ----------
  Future<List<SyncConflict>> loadSyncConflicts() async {
    final db = await database;
    final rows = await db.query('sync_conflicts',
        orderBy: 'created_at DESC');
    return rows.map((r) => SyncConflict.fromMap(r)).toList();
  }

  Future<void> saveSyncConflict(SyncConflict c) async {
    final db = await database;
    await db.insert('sync_conflicts', c.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteSyncConflict(String id) async {
    final db = await database;
    await db.delete('sync_conflicts', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- .db কপির আগে নিরাপদে বন্ধ করা ----------
  /// ব্যাকআপ স্ট্রিমকে .db ফাইল কপি করার আগে অবশ্যই এটি
  /// ডাকতে হবে: WAL চেকপয়েন্ট চালিয়ে ডাটাবেজ হ্যান্ডল বন্ধ
  /// করা হয়, যাতে কপি করা ফাইলটি সম্পূর্ণ ও অক্ষত থাকে।
  /// কপি শেষে [reopen] ডেকে আবার খুলতে হবে।
  /// (sqflite-এর ডিফল্ট জার্নাল মোডে চেকপয়েন্ট কার্যত
  /// no-op, তবু WAL চালু থাকলেও ফাইল নিরাপদ থাকে।)
  Future<void> checkpointAndClose() async {
    final db = _db;
    if (db == null) return;
    _db = null;
    try {
      await db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    } finally {
      await db.close();
    }
  }

  /// [checkpointAndClose]-এর পর ডাটাবেজ আবার খোলে।
  Future<void> reopen() async {
    await database;
  }

  // ---------- পুরো ডেটা: ব্যাকআপ / রিস্টোর ----------
  /// ব্যাকআপ ফাইলের জন্য সব টেবিলের ডেটা এক JSON-যোগ্য ম্যাপে।
  /// backup_records বাদ — সেটি ব্যাকআপের মেটাডেটা, ব্যাকআপের
  /// ডেটা নয়; রিস্টোরে সেটি বসালে লুপ তৈরি হতো।
  Future<Map<String, dynamic>> exportAll() async {
    final targets = await loadTargets();
    final incentives = await loadIncentives();
    final claims = await loadClaims();
    final sales = await loadSales();
    final stockItems = await loadStockItems();
    final saleRecords = await loadSaleRecords();
    final customers = await loadCustomers();
    final shops = await loadShops();
    final staff = await loadStaff();
    final retailers = await loadRetailers();
    final policies = await loadPolicies();
    final auditLog = await loadAuditLog(limit: 10000);
    final partnerSettings = await loadPartnerSettings();
    final users = await loadUsers();
    final cashBookEntries = await loadCashBookEntries();
    final bankAccounts = await loadBankAccounts();
    final syncConflicts = await loadSyncConflicts();
    final modelCosts = await loadModelCosts();
    return {
      'targets': targets.map((e) => e.toJson()).toList(),
      'incentives': incentives.map((e) => e.toJson()).toList(),
      'claims': claims.map((e) => e.toJson()).toList(),
      'installmentSales': sales.map((e) => e.toJson()).toList(),
      'stockItems': stockItems.map((e) => e.toJson()).toList(),
      'sales': saleRecords.map((e) => e.toJson()).toList(),
      'customers': customers.map((e) => e.toJson()).toList(),
      'shops': shops.map((e) => e.toJson()).toList(),
      'staff': staff.map((e) => e.toJson()).toList(),
      'retailers': retailers.map((e) => e.toJson()).toList(),
      'policies': policies.map((e) => e.toJson()).toList(),
      'auditLog': auditLog.map((e) => e.toJson()).toList(),
      'partnerSettings':
          partnerSettings.map((e) => e.toJson()).toList(),
      'users': users.map((e) => e.toJson()).toList(),
      'cashBookEntries':
          cashBookEntries.map((e) => e.toJson()).toList(),
      'bankAccounts': bankAccounts.map((e) => e.toJson()).toList(),
      'syncConflicts': syncConflicts.map((e) => e.toJson()).toList(),
      // v5: মডেলের ডিফল্ট ক্রয়মূল্য। sales.cost_price
      // SaleRecord.toJson-এর ভেতরেই যায় ('sales' কী-তে)।
      'modelCosts': modelCosts.map((e) => e.toJson()).toList(),
    };
  }

  void _validateImport({
    required List<BrandTarget> targets,
    required List<IncentiveRule> incentives,
    required List<Claim> claims,
    required List<InstallmentSale> sales,
    required List<StockItem> stockItems,
    required List<SaleRecord> salesRecords,
    required List<Customer> customers,
    List<Shop> shops = const [],
    List<StaffMember> staff = const [],
    List<Retailer> retailers = const [],
    List<Policy> policies = const [],
    List<AuditLogEntry> auditLog = const [],
    List<PartnerSetting> partnerSettings = const [],
    List<AppUser> users = const [],
    List<CashBookEntry> cashBookEntries = const [],
    List<BankAccount> bankAccounts = const [],
    List<SyncConflict> syncConflicts = const [],
    List<ModelCost> modelCosts = const [],
  }) {
    // কিছু মুছে ফেলার আগেই সব যাচাই — নষ্ট ডেটা এলে
    // পুরোনো ডেটা অটুট থাকে, কিছুই মোছা হয় না।
    for (final t in targets) {
      if (t.brandId.isEmpty) {
        throw const FormatException('ব্যাকআপে ব্র্যান্ড ছাড়া টার্গেট আছে।');
      }
    }
    for (final r in incentives) {
      if (r.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া ইনসেনটিভ আছে।');
      }
    }
    for (final c in claims) {
      if (c.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া ক্লেইম আছে।');
      }
    }
    for (final s in sales) {
      if (s.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া কিস্তি বিক্রি আছে।');
      }
    }
    final imeis = <String>{};
    for (final s in stockItems) {
      if (s.id.isEmpty || s.imei.isEmpty) {
        throw const FormatException('ব্যাকআপে IMEI ছাড়া স্টক আইটেম আছে।');
      }
      if (!imeis.add(s.imei)) {
        throw FormatException('ব্যাকআপে একই IMEI দুবার আছে: ${s.imei}।');
      }
    }
    for (final s in salesRecords) {
      if (s.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া বিক্রি আছে।');
      }
    }
    final phones = <String>{};
    for (final c in customers) {
      if (c.id.isEmpty || c.phone.isEmpty) {
        throw const FormatException('ব্যাকআপে ফোন ছাড়া কাস্টমার আছে।');
      }
      if (!phones.add(c.phone)) {
        throw FormatException('ব্যাকআপে একই ফোন দুবার আছে: ${c.phone}।');
      }
    }
    for (final s in shops) {
      if (s.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া দোকান আছে।');
      }
    }
    for (final s in staff) {
      if (s.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া স্টাফ আছে।');
      }
    }
    for (final r in retailers) {
      if (r.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া রিটেইলার আছে।');
      }
    }
    for (final p in policies) {
      if (p.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া পলিসি আছে।');
      }
    }
    for (final e in auditLog) {
      if (e.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া অডিট লগ আছে।');
      }
    }
    for (final s in partnerSettings) {
      if (s.partnerId.isEmpty) {
        throw const FormatException(
            'ব্যাকআপে পার্টনার ছাড়া SLA সেটিং আছে।');
      }
    }
    for (final u in users) {
      if (u.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া ব্যবহারকারী আছে।');
      }
    }
    for (final e in cashBookEntries) {
      if (e.id.isEmpty) {
        throw const FormatException(
            'ব্যাকআপে id ছাড়া ক্যাশ বইয়ের এন্ট্রি আছে।');
      }
    }
    for (final a in bankAccounts) {
      if (a.id.isEmpty) {
        throw const FormatException(
            'ব্যাকআপে id ছাড়া ব্যাংক অ্যাকাউন্ট আছে।');
      }
    }
    for (final c in syncConflicts) {
      if (c.id.isEmpty) {
        throw const FormatException('ব্যাকআপে id ছাড়া সিঙ্ক সংঘাত আছে।');
      }
    }
    for (final c in modelCosts) {
      if (c.id.isEmpty || c.brandId.isEmpty) {
        throw const FormatException(
            'ব্যাকআপে ব্র্যান্ড ছাড়া মডেলের ক্রয়মূল্য আছে।');
      }
    }
  }

  /// রিস্টোর: আগের সব ডেটা মুছে ব্যাকআপের ডেটা বসায়।
  /// পুরোটাই একটিমাত্র transaction-এর ভেতরে হয় (atomic):
  /// প্রথমে সব যাচাই করা হয় — নষ্ট ডেটা হলে কিছু মোছার
  /// আগেই throw হয়; তারপর মুছে + নতুন ডেটা বসানো হয়।
  /// ভেতরে save* মেথড ডাকা হয় না — সেগুলো নিজের db
  /// হ্যান্ডল ব্যবহার করে, transaction-এর বাইরে যেত।
  /// backup_records রিস্টোর হয় না — সেটি এই ডিভাইসে তৈরি
  /// ব্যাকআপগুলোর মেটাডেটা; ব্যাকআপ ফাইলে সেটি থাকলেও
  /// উপেক্ষা করা হয় (লুপ এড়াতে)।
  Future<void> importAll({
    required List<BrandTarget> targets,
    required List<IncentiveRule> incentives,
    required List<Claim> claims,
    required List<InstallmentSale> sales,
    List<StockItem> stockItems = const [],
    List<SaleRecord> salesRecords = const [],
    List<Customer> customers = const [],
    List<Shop> shops = const [],
    List<StaffMember> staff = const [],
    List<Retailer> retailers = const [],
    List<Policy> policies = const [],
    List<AuditLogEntry> auditLog = const [],
    List<PartnerSetting> partnerSettings = const [],
    List<AppUser> users = const [],
    List<CashBookEntry> cashBookEntries = const [],
    List<BankAccount> bankAccounts = const [],
    List<SyncConflict> syncConflicts = const [],
    List<ModelCost> modelCosts = const [],
  }) async {
    // ১) যাচাই — কিছু মোছার আগেই।
    _validateImport(
      targets: targets,
      incentives: incentives,
      claims: claims,
      sales: sales,
      stockItems: stockItems,
      salesRecords: salesRecords,
      customers: customers,
      shops: shops,
      staff: staff,
      retailers: retailers,
      policies: policies,
      auditLog: auditLog,
      partnerSettings: partnerSettings,
      users: users,
      cashBookEntries: cashBookEntries,
      bankAccounts: bankAccounts,
      syncConflicts: syncConflicts,
      modelCosts: modelCosts,
    );
    // খালি month থাকলে চলতি মাস ধরা হয় (পুরোনো ব্যাকআপের জন্য)।
    final month = _currentMonth();
    final normTargets = targets
        .map((t) => t.month.isEmpty ? t.copyWith(month: month) : t)
        .toList();

    // ২) এক transaction-এ মুছে + বসানো।
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('settlement_receipts');
      await txn.delete('installment_sales');
      await txn.delete('claims');
      await txn.delete('incentive_rules');
      await txn.delete('brand_targets');
      await txn.delete('stock_items');
      await txn.delete('sales');
      await txn.delete('customers');
      await txn.delete('shops');
      await txn.delete('staff');
      await txn.delete('retailers');
      await txn.delete('policies');
      await txn.delete('audit_log');
      await txn.delete('partner_settings');
      await txn.delete('users');
      await txn.delete('cash_book_entries');
      await txn.delete('bank_accounts');
      await txn.delete('sync_conflicts');
      await txn.delete('model_costs');
      // backup_records ইচ্ছা করে মোছা হয় না — রিস্টোরের
      // বাইরে থাকে (উপরের ডক দেখুন)।

      for (final t in normTargets) {
        await txn.insert('brand_targets', {
          'brand_id': t.brandId,
          'month': t.month,
          'target_qty': t.targetQty,
          'achieved_qty': t.achievedQty,
          'target_amount': t.targetAmount,
          'achieved_amount': t.achievedAmount,
        });
      }
      for (final r in incentives) {
        await txn.insert('incentive_rules', {
          'id': r.id,
          'brand_id': r.brandId,
          'title': r.title,
          'type': r.type.name,
          'amount_per_unit': r.amountPerUnit,
          'period': r.period,
          'policy_note': r.policyNote,
          'document_path': r.documentPath,
        });
      }
      for (final c in claims) {
        await txn.insert('claims', {
          'id': c.id,
          'brand_id': c.brandId,
          'title': c.title,
          'amount': c.amount,
          'status': c.status.name,
          'date': c.date.toIso8601String(),
          'reference_no': c.referenceNo.isEmpty
              ? referenceNoForId(c.id)
              : c.referenceNo,
          'document_path': c.documentPath,
        });
      }
      for (final s in sales) {
        await txn.insert('installment_sales', _saleRow(s));
        for (final r in s.receipts) {
          await txn.insert('settlement_receipts', {
            'id': r.id,
            'sale_id': s.id,
            'amount': r.amount,
            'date': r.date.toIso8601String(),
            'bank_reference': r.bankReference,
            'note': r.note,
            'fee_amount': r.feeAmount,
            'fee_reason': r.feeReason,
            'bank_matched': r.bankMatched ? 1 : 0,
            'clawback': r.clawback ? 1 : 0,
            'document_path': r.documentPath,
          });
        }
      }
      for (final s in stockItems) {
        await txn.insert('stock_items', _stockRow(s));
      }
      for (final s in salesRecords) {
        await txn.insert('sales', _saleRecordRow(s));
      }
      for (final c in customers) {
        await txn.insert('customers', {
          'id': c.id,
          'name': c.name,
          'phone': c.phone,
          'nid': c.nid,
          'created_at': c.createdAt.toIso8601String(),
        });
      }
      for (final s in shops) {
        await txn.insert('shops', {
          'id': s.id,
          'name': s.name,
          'brand_id': s.brandId,
          'address': s.address,
          'phone': s.phone,
          'created_at': s.createdAt.toIso8601String(),
        });
      }
      for (final s in staff) {
        await txn.insert('staff', {
          'id': s.id,
          'name': s.name,
          'phone': s.phone,
          'shop_id': s.shopId,
          'role': s.role,
          'created_at': s.createdAt.toIso8601String(),
        });
      }
      for (final r in retailers) {
        await txn.insert('retailers', {
          'id': r.id,
          'name': r.name,
          'phone': r.phone,
          'shop': r.shop,
          'area': r.area,
          'created_at': r.createdAt.toIso8601String(),
        });
      }
      for (final p in policies) {
        await txn.insert('policies', {
          'id': p.id,
          'brand_id': p.brandId,
          'title': p.title,
          'body': p.body,
          'effective_from': p.effectiveFrom?.toIso8601String(),
          'created_at': p.createdAt.toIso8601String(),
        });
      }
      for (final e in auditLog) {
        await txn.insert('audit_log', {
          'id': e.id,
          'entity_type': e.entityType,
          'entity_id': e.entityId,
          'action': e.action,
          'actor': e.actor,
          'detail': e.detail,
          'created_at': e.createdAt.toIso8601String(),
        });
      }
      for (final s in partnerSettings) {
        await txn.insert('partner_settings', {
          'partner_id': s.partnerId,
          'sla_days': s.slaDays,
          'note': s.note,
          'document_path': s.documentPath,
        });
      }
      for (final u in users) {
        await txn.insert('users', u.toMap());
      }
      for (final e in cashBookEntries) {
        await txn.insert('cash_book_entries', e.toMap());
      }
      for (final a in bankAccounts) {
        await txn.insert('bank_accounts', a.toMap());
      }
      for (final c in syncConflicts) {
        await txn.insert('sync_conflicts', c.toMap());
      }
      for (final c in modelCosts) {
        await txn.insert('model_costs', {
          'id': c.id,
          'brand_id': c.brandId,
          'model': c.model,
          'default_cost': c.defaultCost,
          'updated_at': c.updatedAt.toIso8601String(),
        });
      }
    });
  }

  /// প্রতিটি অংশে কয়টি রেকর্ড আছে — সেটিংস স্ক্রিনে দেখানোর জন্য।
  Future<Map<String, int>> counts() async {
    final db = await database;
    Future<int> c(String table) async {
      final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $table');
      return (r.first['n'] as int?) ?? 0;
    }

    return {
      'targets': await c('brand_targets'),
      'incentives': await c('incentive_rules'),
      'claims': await c('claims'),
      'installmentSales': await c('installment_sales'),
      'receipts': await c('settlement_receipts'),
      'stockItems': await c('stock_items'),
      'sales': await c('sales'),
      'customers': await c('customers'),
      'shops': await c('shops'),
      'staff': await c('staff'),
      'retailers': await c('retailers'),
      'policies': await c('policies'),
      'auditLog': await c('audit_log'),
      'partnerSettings': await c('partner_settings'),
      'backupRecords': await c('backup_records'),
      'users': await c('users'),
      'cashBookEntries': await c('cash_book_entries'),
      'bankAccounts': await c('bank_accounts'),
      'syncConflicts': await c('sync_conflicts'),
      'modelCosts': await c('model_costs'),
    };
  }
}
