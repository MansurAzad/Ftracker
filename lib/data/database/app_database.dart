import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/incentive.dart';
import '../models/installment_sale.dart';

/// অ্যাপের একমাত্র ডাটাবেজ — সব ডেটা এই একটি SQLite ফাইলে থাকে:
/// `firoza_tracker.db` (অ্যাপের documents ফোল্ডারে)।
///
/// টেবিলসমূহ:
/// - brand_targets        : ৮ ব্র্যান্ডের মাসিক টার্গেট ও অর্জন
/// - incentive_rules      : রিটেইলার / ব্র্যান্ড শপ / ডিলার ইনসেনটিভ
/// - claims               : ইনসেনটিভ ক্লেইম
/// - installment_sales    : কিস্তিতে বিক্রি (ডাউন পেমেন্টসহ)
/// - settlement_receipts  : পার্টনারের ব্যাংক জমার রিসিট (sale-এর সঙ্গে যুক্ত)
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const String fileName = 'firoza_tracker.db';
  static const int schemaVersion = 1;

  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<String> databasePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, fileName);
  }

  Future<File> databaseFile() async => File(await databasePath());

  Future<Database> _open() async {
    final path = await databasePath();
    return openDatabase(
      path,
      version: schemaVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE brand_targets(
            brand_id TEXT PRIMARY KEY,
            target_qty INTEGER NOT NULL DEFAULT 0,
            achieved_qty INTEGER NOT NULL DEFAULT 0,
            target_amount REAL NOT NULL DEFAULT 0,
            achieved_amount REAL NOT NULL DEFAULT 0,
            month TEXT NOT NULL DEFAULT ''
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
            date TEXT NOT NULL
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
      },
    );
  }

  // ---------- টার্গেট ----------
  Future<List<BrandTarget>> loadTargets() async {
    final db = await database;
    final rows = await db.query('brand_targets');
    return rows
        .map((r) => BrandTarget(
              brandId: r['brand_id'] as String,
              targetQty: r['target_qty'] as int,
              achievedQty: r['achieved_qty'] as int,
              targetAmount: (r['target_amount'] as num).toDouble(),
              achievedAmount: (r['achieved_amount'] as num).toDouble(),
              month: r['month'] as String,
            ))
        .toList();
  }

  Future<void> saveTarget(BrandTarget t) async {
    final db = await database;
    await db.insert(
      'brand_targets',
      {
        'brand_id': t.brandId,
        'target_qty': t.targetQty,
        'achieved_qty': t.achievedQty,
        'target_amount': t.targetAmount,
        'achieved_amount': t.achievedAmount,
        'month': t.month,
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
            }))
        .toList();
  }

  Future<void> saveClaim(Claim c) async {
    final db = await database;
    await db.insert(
      'claims',
      {
        'id': c.id,
        'brand_id': c.brandId,
        'title': c.title,
        'amount': c.amount,
        'status': c.status.name,
        'date': c.date.toIso8601String(),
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

  // ---------- পুরো ডেটা: ব্যাকআপ / রিস্টোর ----------
  /// ব্যাকআপ ফাইলের জন্য সব টেবিলের ডেটা এক JSON-যোগ্য ম্যাপে।
  Future<Map<String, dynamic>> exportAll() async {
    final targets = await loadTargets();
    final incentives = await loadIncentives();
    final claims = await loadClaims();
    final sales = await loadSales();
    return {
      'targets': targets.map((e) => e.toJson()).toList(),
      'incentives': incentives.map((e) => e.toJson()).toList(),
      'claims': claims.map((e) => e.toJson()).toList(),
      'installmentSales': sales.map((e) => e.toJson()).toList(),
    };
  }

  /// রিস্টোর: আগের সব ডেটা মুছে ব্যাকআপের ডেটা বসায় (এক transaction-এ)।
  Future<void> importAll({
    required List<BrandTarget> targets,
    required List<IncentiveRule> incentives,
    required List<Claim> claims,
    required List<InstallmentSale> sales,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('settlement_receipts');
      await txn.delete('installment_sales');
      await txn.delete('claims');
      await txn.delete('incentive_rules');
      await txn.delete('brand_targets');
    });
    for (final t in targets) {
      await saveTarget(t);
    }
    for (final r in incentives) {
      await saveIncentive(r);
    }
    for (final c in claims) {
      await saveClaim(c);
    }
    for (final s in sales) {
      await saveSale(s);
    }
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
    };
  }
}
