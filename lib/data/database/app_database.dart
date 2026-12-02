import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/incentive.dart';
import '../models/installment_sale.dart';
import '../models/stock.dart';

/// অ্যাপের একমাত্র ডাটাবেজ — সব ডেটা এই একটি SQLite ফাইলে থাকে:
/// `firoza_tracker.db` (অ্যাপের documents ফোল্ডারে)।
///
/// স্কিমা v2 (আগে v1 ছিল):
/// - brand_targets        : ৮ ব্র্যান্ডের মাসিক টার্গেট ও অর্জন —
///   v2-তে PRIMARY KEY (brand_id, month), অর্থাৎ প্রতি মাসে
///   প্রতি ব্র্যান্ডের আলাদা সারি।
/// - incentive_rules      : রিটেইলার / ব্র্যান্ড শপ / ডিলার ইনসেনটিভ
/// - claims               : ইনসেনটিভ ক্লেইম (v2-তে reference_no কলাম)
/// - installment_sales    : কিস্তিতে বিক্রি (ডাউন পেমেন্টসহ)
/// - settlement_receipts  : পার্টনারের ব্যাংক জমার রিসিট (sale-এর সঙ্গে যুক্ত)
/// - stock_items          : স্টকের মোবাইল (IMEI UNIQUE) — v2-তে নতুন
/// - sales                : বিক্রির রেকর্ড (নগদ / কিস্তি) — v2-তে নতুন
/// - customers            : ক্রেতা (ফোন UNIQUE) — v2-তে নতুন
///
/// মাইগ্রেশন v1 → v2 (onUpgrade):
/// 1. brand_targets_v2 বানিয়ে পুরোনো সারিগুলো কপি করা হয় —
///    প্রতিটি পুরোনো সারি (ব্র্যান্ডে একটাই ছিল) চলতি মাসের
///    ('yyyy-MM') সারি হয়ে যায়; পুরোনো ডেটা হারায় না।
/// 2. stock_items / sales / customers টেবিল তৈরি হয়।
/// 3. claims-এ reference_no কলাম যোগ হয় এবং পুরোনো প্রতিটি
///    ক্লেইমে 'FZ-' + id-র প্রথম ৮ অক্ষর (বড় হাতের) বসে।
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const String fileName = 'firoza_tracker.db';
  static const int schemaVersion = 2;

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
        await _createV2Schema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _migrateV1ToV2(db);
        }
      },
    );
  }

  /// v2 স্কিমা সরাসরি তৈরি (নতুন ইনস্টলের জন্য)।
  static Future<void> _createV2Schema(DatabaseExecutor db) async {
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
        policy_note TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE claims(
        id TEXT PRIMARY KEY,
        brand_id TEXT NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL,
        date TEXT NOT NULL,
        reference_no TEXT NOT NULL DEFAULT ''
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
        note TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE settlement_receipts(
        id TEXT PRIMARY KEY,
        sale_id TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        date TEXT NOT NULL,
        bank_reference TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        FOREIGN KEY(sale_id) REFERENCES installment_sales(id)
          ON DELETE CASCADE
      )''');
    await _createNewTables(db);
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
        note TEXT NOT NULL DEFAULT ''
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
  Future<Map<String, dynamic>> exportAll() async {
    final targets = await loadTargets();
    final incentives = await loadIncentives();
    final claims = await loadClaims();
    final sales = await loadSales();
    final stockItems = await loadStockItems();
    final saleRecords = await loadSaleRecords();
    final customers = await loadCustomers();
    return {
      'targets': targets.map((e) => e.toJson()).toList(),
      'incentives': incentives.map((e) => e.toJson()).toList(),
      'claims': claims.map((e) => e.toJson()).toList(),
      'installmentSales': sales.map((e) => e.toJson()).toList(),
      'stockItems': stockItems.map((e) => e.toJson()).toList(),
      'sales': saleRecords.map((e) => e.toJson()).toList(),
      'customers': customers.map((e) => e.toJson()).toList(),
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
  }

  /// রিস্টোর: আগের সব ডেটা মুছে ব্যাকআপের ডেটা বসায়।
  /// পুরোটাই একটিমাত্র transaction-এর ভেতরে হয় (atomic):
  /// প্রথমে সব যাচাই করা হয় — নষ্ট ডেটা হলে কিছু মোছার
  /// আগেই throw হয়; তারপর মুছে + নতুন ডেটা বসানো হয়।
  /// ভেতরে save* মেথড ডাকা হয় না — সেগুলো নিজের db
  /// হ্যান্ডল ব্যবহার করে, transaction-এর বাইরে যেত।
  Future<void> importAll({
    required List<BrandTarget> targets,
    required List<IncentiveRule> incentives,
    required List<Claim> claims,
    required List<InstallmentSale> sales,
    List<StockItem> stockItems = const [],
    List<SaleRecord> salesRecords = const [],
    List<Customer> customers = const [],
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
    };
  }
}
