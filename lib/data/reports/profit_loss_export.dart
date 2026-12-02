import 'dart:io';

import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/stock.dart';
import '../profit/profit_calc.dart';

/// লাভ-ক্ষতির (P&L) PDF ও Excel এক্সপোর্ট।
///
/// ReportExport-এর (report_export.dart) প্যাটার্নেই লেখা:
/// শুধু প্লেইন ডেটা নেয় — কোনো provider import নেই; কলার
/// (ProfitLossScreen) provider-এর আগে থেকে হিসাব করা
/// profits/summary/statement প্যারামিটার হিসেবে দেয়।
/// এখানে কোনো লাভের হিসাব নতুন করে করা হয় না — সব মোট
/// profit_calc.summarize / groupByModel / statementForPeriod
/// থেকেই আসে। ফাইলের নাম, তারিখের লেখা ও টাকার লেখার
/// সহায়কগুলো ReportExport-এর মতোই (দুটো ফাইলে আলাদা
/// রাখা হয়েছে, যাতে ReportExport-এ হাত না দিতে হয়)।
///
/// গুরুত্বপূর্ণ: PDF-এর ডিফল্ট ফন্টে (Helvetica) বাংলা গ্লিফ
/// নেই, তাই PDF-এ সব লেখা ইংরেজিতে (ব্র্যান্ডের ইংরেজি নাম,
/// সংখ্যা পশ্চিমা অঙ্কে)। Excel-এ বাংলা লেখা ঠিকমতো থাকে,
/// তাই Excel-এ বাংলা লেবেল ব্যবহার করা হয়েছে।
///
/// এক্সপোর্টে যা যা থাকে (নির্বাচিত সময়কাল / ব্র্যান্ড /
/// চ্যানেলের ফিল্টার করা বিক্রির ওপর):
/// ১. সারসংক্ষেপ — মোট বিক্রি, মোট ক্রয়মূল্য, মোট লাভ,
///    মোট ক্ষতি, নিট লাভ, মোট ফি, জানা/অজানা বিক্রির সংখ্যা।
/// ২. লাভ-ক্ষতির হিসাব (বিবরণী) — বিক্রির লাভ + অর্জিত
///    ইনসেনটিভ − ক্যাশ বুকের খরচ = নিট। ফি প্রতি বিক্রির
///    লাভের ভেতরেই একবার বাদ গেছে, তাই বিবরণীতে আর বাদ
///    দেওয়া হয় না (শুধু তথ্য হিসেবে দেখানো হয়)।
/// ৩. পণ্য অনুযায়ী তালিকা (groupByModel) — ব্র্যান্ড+মডেল,
///    পরিমাণ, বিক্রি, ক্রয়মূল্য, লাভ/ক্ষতি, মার্জিন %।
/// ৪. প্রতি বিক্রির তালিকা — তারিখ, ব্র্যান্ড, মডেল, IMEI,
///    চ্যানেল, বিক্রয়মূল্য, ক্রয়মূল্য, ফি, লাভ/ক্ষতি।
///    IMEI ও চ্যানেল SaleProfit-এ থাকে না, তাই কলার
///    salesById ম্যাপে SaleRecord দেয় — সেখানে না থাকলে
///    IMEI ফাঁকা ও চ্যানেল '—' দেখায়।
/// ক্রয়মূল্য অজানা বিক্রির লাভও অজানা — 'অজানা' / 'Unknown'
/// লেখা হয়, কোনো মোটে ধরা হয় না (profit_calc দেখুন)।
/// বিক্রি হয়নি এমন স্টক (unsold) কখনোই লাভ/ক্ষতিতে ধরা
/// হয় না, তাই এক্সপোর্টেও নেই।
class ProfitLossExport {
  ProfitLossExport._();

  static String _stamp([DateTime? now]) =>
      DateFormat('yyyyMMdd_HHmm').format(now ?? DateTime.now());

  static String _dateLabel(DateTime d) =>
      DateFormat('dd MMM yyyy').format(d);

  static String _money(num v) => v.toStringAsFixed(0);

  static String _moneySigned(num v) =>
      v < 0 ? '- ${_money(-v)}' : _money(v);

  static Future<File> _writeTempFile(
      String fileName, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// প্রতি বিক্রির সারি — PDF (ইংরেজি) ও Excel (বাংলা)
  /// দুটোর জন্যই একই তথ্য, শুধু লেবেল আলাদা।
  /// নতুন প্রথম সাজানো হয়।
  static List<_SaleRow> _saleRows(
    List<SaleProfit> profits,
    Map<String, SaleRecord> salesById,
  ) {
    final sorted = List.of(profits)
      ..sort((a, b) => b.saleDate.compareTo(a.saleDate));
    return sorted.map((p) {
      final sale = salesById[p.saleId];
      return _SaleRow(
        profit: p,
        imei: sale?.imei ?? '',
        channel: sale?.saleType,
      );
    }).toList();
  }

  static String _channelLabel(SaleType? channel, {required bool bangla}) {
    if (channel == null) return bangla ? '—' : '-';
    return bangla ? channel.labelBn : channel.labelEn;
  }

  static String _costText(double? cost, {required bool bangla}) =>
      cost == null ? (bangla ? 'অজানা' : 'Unknown') : _money(cost);

  static String _profitText(double? profit, {required bool bangla}) =>
      profit == null
          ? (bangla ? 'অজানা' : 'Unknown')
          : _moneySigned(profit);

  static String _marginText(double? marginPct) =>
      marginPct == null ? '—' : '${marginPct.toStringAsFixed(1)}%';

  // ---------------- PDF ----------------

  /// লাভ-ক্ষতির PDF (ইংরেজি লেবেল — PDF ফন্টে বাংলা নেই)।
  static Future<File> profitLossPdf({
    required List<SaleProfit> profits,
    required List<ProfitGroup> modelGroups,
    required ProfitSummary summary,
    required ProfitStatement statement,
    required Map<String, SaleRecord> salesById,
    required String Function(String brandId) brandName,
    required String title,
    required DateTime generatedAt,
  }) async {
    final saleRows = _saleRows(profits, salesById);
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
          // ---- সারসংক্ষেপ ----
          pw.Text('Summary',
              style: pw.TextStyle(
                  fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(
              'Total sales: ${profits.length} '
              '(${summary.knownCount} with known cost, '
              '${summary.unknownCount} with unknown cost)',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
              'Total sale value (known cost only): '
              'BDT ${_money(summary.totalSaleValue)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text('Total cost: BDT ${_money(summary.totalCost)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text('Total profit: BDT ${_money(summary.totalProfit)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text('Total loss: BDT ${_money(summary.totalLoss)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
              'Net sale profit/loss: BDT ${_moneySigned(summary.netProfit)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
              'Total finance fees (already deducted inside each '
              'sale profit, shown for information only): '
              'BDT ${_money(summary.totalFees)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          // ---- বিবরণী ----
          pw.Text('Profit & Loss Statement',
              style: pw.TextStyle(
                  fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(
              'Sale profit: BDT ${_moneySigned(statement.grossSaleProfit)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
              'Earned incentive: + BDT ${_money(statement.earnedIncentive)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
              'Cash book expenses: - BDT ${_money(statement.cashExpenses)}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
              'Net profit/loss: BDT ${_moneySigned(statement.netProfit)}',
              style: pw.TextStyle(
                  fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          // ---- পণ্য অনুযায়ী ----
          pw.Text('By Product (Brand + Model)',
              style: pw.TextStyle(
                  fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Table.fromTextArray(
            headers: const [
              'Brand', 'Model', 'Qty', 'Sale Value (BDT)',
              'Cost (BDT)', 'Profit/Loss (BDT)', 'Margin %',
            ],
            data: modelGroups
                .map((g) => [
                      brandName(g.brandId),
                      g.model.isEmpty ? '-' : g.model,
                      g.qty.toString(),
                      _money(g.saleValue),
                      g.qty == 0 ? 'Unknown' : _money(g.cost),
                      g.qty == 0
                          ? 'Unknown'
                          : _moneySigned(g.profit),
                      _marginText(g.marginPct),
                    ])
                .toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
          ),
          if (modelGroups.any((g) => g.unknownCount > 0))
            pw.SizedBox(height: 4),
          if (modelGroups.any((g) => g.unknownCount > 0))
            pw.Text(
              'Note: ${modelGroups.fold<int>(0, (s, g) => s + g.unknownCount)} '
              'sale(s) with unknown cost are not included in the '
              'totals above.',
              style: const pw.TextStyle(fontSize: 9),
            ),
          pw.SizedBox(height: 12),
          // ---- প্রতি বিক্রি ----
          pw.Text('Per Sale',
              style: pw.TextStyle(
                  fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Table.fromTextArray(
            headers: const [
              'Date', 'Brand', 'Model', 'IMEI', 'Channel',
              'Sale Price (BDT)', 'Cost (BDT)', 'Fee (BDT)',
              'Profit/Loss (BDT)',
            ],
            data: saleRows
                .map((r) => [
                      _dateLabel(r.profit.saleDate),
                      brandName(r.profit.brandId),
                      r.profit.model.isEmpty ? '-' : r.profit.model,
                      r.imei.isEmpty ? '-' : r.imei,
                      _channelLabel(r.channel, bangla: false),
                      _money(r.profit.salePrice),
                      _costText(r.profit.costPrice, bangla: false),
                      _money(r.profit.feeTotal),
                      _profitText(r.profit.profit, bangla: false),
                    ])
                .toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
              'Note: unsold stock is never counted as profit or loss. '
              'Totals above include only sales with a known cost price.',
              style: const pw.TextStyle(fontSize: 9)),
        ],
      ),
    );
    final bytes = await doc.save();
    return _writeTempFile(
        'firoza_profit_loss_${_stamp(generatedAt)}.pdf', bytes);
  }

  // ---------------- Excel ----------------

  /// লাভ-ক্ষতির Excel (বাংলা লেবেল)।
  static Future<File> profitLossExcel({
    required List<SaleProfit> profits,
    required List<ProfitGroup> modelGroups,
    required ProfitSummary summary,
    required ProfitStatement statement,
    required Map<String, SaleRecord> salesById,
    required String Function(String brandId) brandName,
    required String title,
  }) async {
    final saleRows = _saleRows(profits, salesById);
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([TextCellValue(title)]);
    sheet.appendRow([]);
    // ---- সারসংক্ষেপ ----
    sheet.appendRow([TextCellValue('সারসংক্ষেপ')]);
    sheet.appendRow([
      TextCellValue('মোট বিক্রি: ${profits.length} টি'),
      TextCellValue('ক্রয়মূল্য জানা: ${summary.knownCount} টি'),
      TextCellValue('ক্রয়মূল্য অজানা: ${summary.unknownCount} টি'),
    ]);
    sheet.appendRow([
      TextCellValue('মোট বিক্রি (৳)'),
      TextCellValue(_money(summary.totalSaleValue)),
    ]);
    sheet.appendRow([
      TextCellValue('মোট ক্রয়মূল্য (৳)'),
      TextCellValue(_money(summary.totalCost)),
    ]);
    sheet.appendRow([
      TextCellValue('মোট লাভ (৳)'),
      TextCellValue(_money(summary.totalProfit)),
    ]);
    sheet.appendRow([
      TextCellValue('মোট ক্ষতি (৳)'),
      TextCellValue(_money(summary.totalLoss)),
    ]);
    sheet.appendRow([
      TextCellValue('বিক্রির নিট লাভ/ক্ষতি (৳)'),
      TextCellValue(_moneySigned(summary.netProfit)),
    ]);
    sheet.appendRow([
      TextCellValue('মোট ফি (৳) — লাভের ভেতরেই বাদ গেছে, শুধু তথ্য'),
      TextCellValue(_money(summary.totalFees)),
    ]);
    sheet.appendRow([]);
    // ---- বিবরণী ----
    sheet.appendRow([TextCellValue('লাভ-ক্ষতির হিসাব')]);
    sheet.appendRow([
      TextCellValue('বিক্রির লাভ (৳)'),
      TextCellValue(_moneySigned(statement.grossSaleProfit)),
    ]);
    sheet.appendRow([
      TextCellValue('অর্জিত ইনসেনটিভ (৳)'),
      TextCellValue('+ ${_money(statement.earnedIncentive)}'),
    ]);
    sheet.appendRow([
      TextCellValue('ক্যাশ বুকের খরচ (৳)'),
      TextCellValue('- ${_money(statement.cashExpenses)}'),
    ]);
    sheet.appendRow([
      TextCellValue('নিট লাভ/ক্ষতি (৳)'),
      TextCellValue(_moneySigned(statement.netProfit)),
    ]);
    sheet.appendRow([]);
    // ---- পণ্য অনুযায়ী ----
    sheet.appendRow([TextCellValue('পণ্য অনুযায়ী লাভ-ক্ষতি')]);
    sheet.appendRow([
      TextCellValue('ব্র্যান্ড'),
      TextCellValue('মডেল'),
      TextCellValue('পরিমাণ'),
      TextCellValue('বিক্রি (৳)'),
      TextCellValue('ক্রয়মূল্য (৳)'),
      TextCellValue('লাভ / ক্ষতি (৳)'),
      TextCellValue('মার্জিন %'),
      TextCellValue('ক্রয়মূল্য অজানা (টি)'),
    ]);
    for (final g in modelGroups) {
      sheet.appendRow([
        TextCellValue(brandName(g.brandId)),
        TextCellValue(g.model.isEmpty ? 'মডেল লেখা হয়নি' : g.model),
        TextCellValue(g.qty.toString()),
        TextCellValue(_money(g.saleValue)),
        TextCellValue(g.qty == 0 ? 'অজানা' : _money(g.cost)),
        TextCellValue(
            g.qty == 0 ? 'অজানা' : _moneySigned(g.profit)),
        TextCellValue(_marginText(g.marginPct)),
        TextCellValue(g.unknownCount.toString()),
      ]);
    }
    sheet.appendRow([]);
    // ---- প্রতি বিক্রি ----
    sheet.appendRow([TextCellValue('প্রতি বিক্রির তালিকা')]);
    sheet.appendRow([
      TextCellValue('তারিখ'),
      TextCellValue('ব্র্যান্ড'),
      TextCellValue('মডেল'),
      TextCellValue('IMEI'),
      TextCellValue('চ্যানেল'),
      TextCellValue('বিক্রয়মূল্য (৳)'),
      TextCellValue('ক্রয়মূল্য (৳)'),
      TextCellValue('ফি (৳)'),
      TextCellValue('লাভ / ক্ষতি (৳)'),
    ]);
    for (final r in saleRows) {
      sheet.appendRow([
        TextCellValue(_dateLabel(r.profit.saleDate)),
        TextCellValue(brandName(r.profit.brandId)),
        TextCellValue(
            r.profit.model.isEmpty ? 'মডেল লেখা হয়নি' : r.profit.model),
        TextCellValue(r.imei),
        TextCellValue(_channelLabel(r.channel, bangla: true)),
        TextCellValue(_money(r.profit.salePrice)),
        TextCellValue(_costText(r.profit.costPrice, bangla: true)),
        TextCellValue(_money(r.profit.feeTotal)),
        TextCellValue(_profitText(r.profit.profit, bangla: true)),
      ]);
    }
    sheet.appendRow([]);
    sheet.appendRow([
      TextCellValue(
          'নোট: বিক্রি হয়নি এমন স্টক লাভ/ক্ষতিতে ধরা হয় না। '
          'মোটগুলো শুধু ক্রয়মূল্য-জানা বিক্রির ওপর ধরা।'),
    ]);
    final bytes = excel.encode();
    if (bytes == null) throw const FormatException('Excel তৈরি হয়নি');
    return _writeTempFile(
        'firoza_profit_loss_${_stamp()}.xlsx', bytes);
  }
}

/// প্রতি বিক্রির এক্সপোর্ট সারি — SaleProfit + SaleRecord
/// থেকে নেওয়া IMEI ও চ্যানেল।
class _SaleRow {
  final SaleProfit profit;
  final String imei;
  final SaleType? channel;

  const _SaleRow({
    required this.profit,
    required this.imei,
    required this.channel,
  });
}
