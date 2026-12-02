import 'dart:io';

import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/models/incentive.dart';

/// ইনসেনটিভ, ক্লেইম ও টার্গেটের PDF ও Excel এক্সপোর্ট।
///
/// শুধু প্লেইন ডেটা নেয় — কোনো provider import নেই; কলার
/// (ReportsScreen) ফিল্টার করা তালিকা প্যারামিটার হিসেবে দেয়।
///
/// গুরুত্বপূর্ণ: PDF-এর ডিফল্ট ফন্টে (Helvetica) বাংলা গ্লিফ
/// নেই, তাই PDF-এ সব লেখা ইংরেজিতে (ব্র্যান্ডের ইংরেজি নাম,
/// সংখ্যা পশ্চিমা অঙ্কে)। Excel-এ বাংলা লেখা ঠিকমতো থাকে,
/// তাই Excel-এ বাংলা লেবেল ব্যবহার করা হয়েছে।
class ReportExport {
  ReportExport._();

  static String _stamp([DateTime? now]) =>
      DateFormat('yyyyMMdd_HHmm').format(now ?? DateTime.now());

  static String _dateLabel(DateTime d) =>
      DateFormat('dd MMM yyyy').format(d);

  static String _money(num v) => v.toStringAsFixed(0);

  static Future<File> _writeTempFile(
      String fileName, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  // ---------------- ইনসেনটিভ ----------------

  static List<List<String>> _incentiveRows(
    List<IncentiveRule> rules,
    String Function(String brandId) brandName, {
    required bool bangla,
  }) {
    final rows = <List<String>>[];
    for (final r in rules) {
      rows.add([
        brandName(r.brandId),
        r.title,
        bangla ? r.type.labelBn : r.type.labelEn,
        _money(r.amountPerUnit),
        r.period,
        r.policyNote,
        r.documentPath.isNotEmpty ? (bangla ? 'আছে' : 'Yes') : '-',
      ]);
    }
    return rows;
  }

  /// ইনসেনটিভ নিয়মের PDF।
  static Future<File> incentivesPdf({
    required List<IncentiveRule> rules,
    required String Function(String brandId) brandName,
    required String title,
    required DateTime generatedAt,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Firoza Enterprise • Generated ${_dateLabel(generatedAt)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.Table.fromTextArray(
            headers: const [
              'Brand', 'Rule', 'Type', 'Per Unit (BDT)', 'Period',
              'Policy Note', 'Document',
            ],
            data: _incentiveRows(rules, brandName, bangla: false),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
          ),
          pw.SizedBox(height: 12),
          pw.Text('Total rules: ${rules.length}',
              style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
    final bytes = await doc.save();
    return _writeTempFile(
        'firoza_incentives_${_stamp(generatedAt)}.pdf', bytes);
  }

  /// ইনসেনটিভ নিয়মের Excel।
  static Future<File> incentivesExcel({
    required List<IncentiveRule> rules,
    required String Function(String brandId) brandName,
    required String title,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([TextCellValue(title)]);
    sheet.appendRow([
      TextCellValue('ব্র্যান্ড'),
      TextCellValue('নিয়ম'),
      TextCellValue('ধরন'),
      TextCellValue('প্রতি ইউনিট (৳)'),
      TextCellValue('সময়কাল'),
      TextCellValue('পলিসি নোট'),
      TextCellValue('ডকুমেন্ট'),
    ]);
    for (final row in _incentiveRows(rules, brandName, bangla: true)) {
      sheet.appendRow(row.map(TextCellValue.new).toList());
    }
    sheet.appendRow(
        [TextCellValue('মোট নিয়ম: ${rules.length}')]);
    final bytes = excel.encode();
    if (bytes == null) throw const FormatException('Excel তৈরি হয়নি');
    return _writeTempFile(
        'firoza_incentives_${_stamp()}.xlsx', bytes);
  }

  // ---------------- ক্লেইম ----------------

  static List<List<String>> _claimRows(
    List<Claim> claims,
    String Function(String brandId) brandName, {
    required bool bangla,
  }) {
    final rows = <List<String>>[];
    for (final c in claims) {
      rows.add([
        _dateLabel(c.date),
        brandName(c.brandId),
        c.title,
        c.referenceNo,
        _money(c.amount),
        bangla ? c.status.labelBn : c.status.name,
        c.documentPath.isNotEmpty ? (bangla ? 'আছে' : 'Yes') : '-',
      ]);
    }
    return rows;
  }

  /// ক্লেইমের PDF।
  static Future<File> claimsPdf({
    required List<Claim> claims,
    required String Function(String brandId) brandName,
    required String title,
    required DateTime generatedAt,
  }) async {
    final total = claims.fold<double>(0, (s, c) => s + c.amount);
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Firoza Enterprise • Generated ${_dateLabel(generatedAt)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.Table.fromTextArray(
            headers: const [
              'Date', 'Brand', 'Claim', 'Reference', 'Amount (BDT)',
              'Status', 'Document',
            ],
            data: _claimRows(claims, brandName, bangla: false),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
              'Total claims: ${claims.length} • Total amount: BDT ${_money(total)}',
              style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
    final bytes = await doc.save();
    return _writeTempFile(
        'firoza_claims_${_stamp(generatedAt)}.pdf', bytes);
  }

  /// ক্লেইমের Excel।
  static Future<File> claimsExcel({
    required List<Claim> claims,
    required String Function(String brandId) brandName,
    required String title,
  }) async {
    final total = claims.fold<double>(0, (s, c) => s + c.amount);
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([TextCellValue(title)]);
    sheet.appendRow([
      TextCellValue('তারিখ'),
      TextCellValue('ব্র্যান্ড'),
      TextCellValue('ক্লেইম'),
      TextCellValue('রেফারেন্স নম্বর'),
      TextCellValue('পরিমাণ (৳)'),
      TextCellValue('অবস্থা'),
      TextCellValue('ডকুমেন্ট'),
    ]);
    for (final row in _claimRows(claims, brandName, bangla: true)) {
      sheet.appendRow(row.map(TextCellValue.new).toList());
    }
    sheet.appendRow([
      TextCellValue('মোট ক্লেইম: ${claims.length}'),
      TextCellValue('মোট পরিমাণ: ৳ ${_money(total)}'),
    ]);
    final bytes = excel.encode();
    if (bytes == null) throw const FormatException('Excel তৈরি হয়নি');
    return _writeTempFile('firoza_claims_${_stamp()}.xlsx', bytes);
  }

  // ---------------- টার্গেট ----------------

  static List<List<String>> _targetRows(
    List<BrandTarget> targets,
    Map<String, double> earnedByBrand,
    String Function(String brandId) brandName, {
    required bool bangla,
  }) {
    final rows = <List<String>>[];
    for (final t in targets) {
      final progress = t.targetQty == 0
          ? '0%'
          : '${(t.achievedQty / t.targetQty * 100).toStringAsFixed(1)}%';
      rows.add([
        brandName(t.brandId),
        t.month,
        t.targetQty.toString(),
        t.achievedQty.toString(),
        _money(t.targetAmount),
        _money(t.achievedAmount),
        _money(earnedByBrand[t.brandId] ?? 0),
        progress,
      ]);
    }
    return rows;
  }

  /// টার্গেট বনাম অর্জনের PDF।
  static Future<File> targetsPdf({
    required List<BrandTarget> targets,
    required Map<String, double> earnedByBrand,
    required String Function(String brandId) brandName,
    required String title,
    required DateTime generatedAt,
  }) async {
    final totalTarget =
        targets.fold<double>(0, (s, t) => s + t.targetAmount);
    final totalAchieved =
        targets.fold<double>(0, (s, t) => s + t.achievedAmount);
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Firoza Enterprise • Generated ${_dateLabel(generatedAt)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.Table.fromTextArray(
            headers: const [
              'Brand', 'Month', 'Target Qty', 'Achieved Qty',
              'Target (BDT)', 'Achieved (BDT)', 'Earned Incentive (BDT)',
              'Progress',
            ],
            data: _targetRows(targets, earnedByBrand, brandName,
                bangla: false),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
              'Total target: BDT ${_money(totalTarget)} • '
              'Total achieved: BDT ${_money(totalAchieved)}',
              style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
    final bytes = await doc.save();
    return _writeTempFile(
        'firoza_targets_${_stamp(generatedAt)}.pdf', bytes);
  }

  /// টার্গেট বনাম অর্জনের Excel।
  static Future<File> targetsExcel({
    required List<BrandTarget> targets,
    required Map<String, double> earnedByBrand,
    required String Function(String brandId) brandName,
    required String title,
  }) async {
    final totalTarget =
        targets.fold<double>(0, (s, t) => s + t.targetAmount);
    final totalAchieved =
        targets.fold<double>(0, (s, t) => s + t.achievedAmount);
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([TextCellValue(title)]);
    sheet.appendRow([
      TextCellValue('ব্র্যান্ড'),
      TextCellValue('মাস'),
      TextCellValue('টার্গেট (পিস)'),
      TextCellValue('অর্জন (পিস)'),
      TextCellValue('টার্গেট (৳)'),
      TextCellValue('অর্জন (৳)'),
      TextCellValue('অর্জিত ইনসেনটিভ (৳)'),
      TextCellValue('অগ্রগতি'),
    ]);
    for (final row in _targetRows(targets, earnedByBrand, brandName,
        bangla: true)) {
      sheet.appendRow(row.map(TextCellValue.new).toList());
    }
    sheet.appendRow([
      TextCellValue('মোট টার্গেট: ৳ ${_money(totalTarget)}'),
      TextCellValue('মোট অর্জন: ৳ ${_money(totalAchieved)}'),
    ]);
    final bytes = excel.encode();
    if (bytes == null) throw const FormatException('Excel তৈরি হয়নি');
    return _writeTempFile('firoza_targets_${_stamp()}.xlsx', bytes);
  }
}
