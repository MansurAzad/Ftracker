import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';
import '../models/installment_sale.dart';
import '../models/stock.dart';

/// একক বিক্রির শেয়ারযোগ্য রসিদ (P2-8) — নগদ বা কিস্তি (EMI)।
///
/// দুটো রূপ:
/// 1. PDF ফাইল — [ReportExport]-এর মতোই (lib/data/reports/
///    report_export.dart) ডিফল্ট Helvetica ফন্টে বানানো হয়।
///    ওই ফন্টে বাংলা গ্লিফ নেই, তাই PDF-এ সব লেবেল ইংরেজিতে
///    ও সংখ্যা পশ্চিমা অঙ্কে হয়। কোথাও এমবেডেড বাংলা ফন্ট
///    ব্যবহার করা হয়নি — কারণ এই প্রজেক্টে এখনো কোনো বাংলা
///    ফন্ট ফাইল (assets-এ .ttf বা rootBundle দিয়ে লোড) নেই;
///    report_export.dart-ও একই সীমা মেনে PDF ইংরেজিতে বানায়।
///    PDF-এর ভেতরেই এই সীমাটা লেখা থাকে।
/// 2. পুরো বাংলা টেক্সট সারাংশ — [toBengaliText] — WhatsApp /
///    SMS-এ শেয়ার করলে বাংলা ঠিকমতো দেখায়। এটাই আসল বাংলা রসিদ।
///
/// নিয়ম (অবশ্যই মানতে হবে): রসিদে কোথাও ক্রেতার কাছ থেকে
/// কিস্তি আদায়ের কথা বলা হয় না। EMI-তে বাকি টাকা ফাইন্যান্স
/// কোম্পানির কাছ থেকে দোকানের ব্যাংক অ্যাকাউন্টে আসার কথা —
/// ক্রেতার কিস্তি আদায় করা ফাইন্যান্স কোম্পানির দায়িত্ব।
class SaleReceipt {
  /// দোকানের নাম — বিক্রির সঙ্গে দোকান (shopId) থাকলে সেই
  /// দোকানের নাম, না থাকলে 'Firoza Enterprise'।
  final String shopName;
  final String receiptNo;
  final DateTime saleDate;
  final String customerName;
  final String customerPhone;
  final String brandId;
  final String brandNameEn;
  final String brandNameBn;
  final String model;
  final String imei;
  final bool isEmi;

  /// মোট দাম (EMI-তে emiPrice, না থাকলে cashPrice)।
  final double totalPrice;

  /// নগদে পরিশোধ / EMI-তে সঙ্গে সঙ্গে পাওয়া ডাউন পেমেন্ট।
  final double amountPaid;

  final String partnerId;
  final String customPartnerName;
  final String partnerNameEn;
  final String partnerNameBn;

  /// EMI: পার্টনারের কাছ থেকে পাওনা / ব্যাংকে এসেছে / বাকি।
  /// নগদ বিক্রিতে তিনটিই ০।
  final double partnerDue;
  final double partnerReceived;
  final double partnerOutstanding;

  final int tenureMonths;
  final String applicationId;

  /// true = EMI বিক্রির যুক্ত কিস্তি-বিক্রির রেকর্ডটি পাওয়া
  /// যায়নি — পার্টনারের ব্যাংক জমার হিসাব আসলে জানা নেই।
  /// তখন partnerReceived ০ দেখালেও সেটি "কিছু আসেনি" নয়,
  /// "জানা নেই" — রসিদে সেই সতর্কতা লেখা থাকে।
  final bool settlementUnknown;

  const SaleReceipt({
    required this.shopName,
    required this.receiptNo,
    required this.saleDate,
    this.customerName = '',
    this.customerPhone = '',
    required this.brandId,
    required this.brandNameEn,
    required this.brandNameBn,
    this.model = '',
    this.imei = '',
    required this.isEmi,
    required this.totalPrice,
    required this.amountPaid,
    this.partnerId = '',
    this.customPartnerName = '',
    this.partnerNameEn = '',
    this.partnerNameBn = '',
    this.partnerDue = 0,
    this.partnerReceived = 0,
    this.partnerOutstanding = 0,
    this.tenureMonths = 0,
    this.applicationId = '',
    this.settlementUnknown = false,
  });

  static BrandInfo _brand(String brandId) => kBrands.firstWhere(
        (b) => b.id == brandId,
        orElse: () => kBrands.first,
      );

  static String _partnerBn(String partnerId, String customName) {
    if (partnerId == 'other' && customName.trim().isNotEmpty) {
      return customName.trim();
    }
    return partnerById(partnerId).nameBn;
  }

  /// নগদ বিক্রির রসিদ (SaleRecord থেকে)।
  factory SaleReceipt.forCashSale({
    required SaleRecord sale,
    required String shopName,
  }) {
    final brand = _brand(sale.brandId);
    return SaleReceipt(
      shopName: shopName,
      receiptNo: sale.id,
      saleDate: sale.saleDate,
      customerName: sale.customerName,
      customerPhone: sale.customerPhone,
      brandId: sale.brandId,
      brandNameEn: brand.name,
      brandNameBn: brand.nameBn,
      model: sale.model,
      imei: sale.imei,
      isEmi: false,
      totalPrice: sale.totalPrice,
      amountPaid: sale.amountPaid,
    );
  }

  /// কিস্তি (EMI) বিক্রির রসিদ (InstallmentSale থেকে)।
  /// InstallmentSale-এ দোকানের (shop) তথ্য নেই, তাই shopName
  /// না দিলে 'Firoza Enterprise' ধরা হয়।
  factory SaleReceipt.forEmiSale({
    required InstallmentSale sale,
    String shopName = 'Firoza Enterprise',
  }) {
    final brand = _brand(sale.brandId);
    return SaleReceipt(
      shopName: shopName,
      receiptNo: sale.id,
      saleDate: sale.saleDate,
      customerName: sale.customerName,
      customerPhone: sale.customerPhone,
      brandId: sale.brandId,
      brandNameEn: brand.name,
      brandNameBn: brand.nameBn,
      model: sale.model,
      imei: sale.imei,
      isEmi: true,
      totalPrice: sale.totalPrice,
      amountPaid: sale.downPayment,
      partnerId: sale.partnerId,
      customPartnerName: sale.customPartnerName,
      partnerNameEn: partnerNameFor(sale.partnerId, sale.customPartnerName),
      partnerNameBn: _partnerBn(sale.partnerId, sale.customPartnerName),
      partnerDue: sale.partnerDue,
      partnerReceived: sale.partnerReceived,
      partnerOutstanding: sale.partnerOutstanding,
      tenureMonths: sale.tenureMonths,
      applicationId: sale.partnerApplicationId,
    );
  }

  /// বিক্রির তালিকার (SaleRecord) রসিদ — EMI বিক্রি হলে যুক্ত
  /// কিস্তি-বিক্রির (InstallmentSale) সেটেলমেন্টের হিসাবই
  /// দেখানো হয়; যুক্ত রেকর্ড না থাকলে SaleRecord-এর হিসাব।
  factory SaleReceipt.forSaleRecord({
    required SaleRecord sale,
    InstallmentSale? emiSale,
    required String shopName,
  }) {
    if (sale.saleType == SaleType.emi && emiSale != null) {
      return SaleReceipt.forEmiSale(sale: emiSale, shopName: shopName);
    }
    if (sale.saleType == SaleType.emi) {
      final brand = _brand(sale.brandId);
      return SaleReceipt(
        shopName: shopName,
        receiptNo: sale.id,
        saleDate: sale.saleDate,
        customerName: sale.customerName,
        customerPhone: sale.customerPhone,
        brandId: sale.brandId,
        brandNameEn: brand.name,
        brandNameBn: brand.nameBn,
        model: sale.model,
        imei: sale.imei,
        isEmi: true,
        totalPrice: sale.totalPrice,
        amountPaid: sale.amountPaid,
        partnerId: sale.partnerId,
        partnerNameEn: partnerNameFor(sale.partnerId, ''),
        partnerNameBn: _partnerBn(sale.partnerId, ''),
        // যুক্ত কিস্তি-বিক্রি পাওয়া যায়নি — পার্টনারের ব্যাংক
        // জমার হিসাব জানা নেই, তাই বাকি = মোট - ডাউন পেমেন্ট
        // হিসেবে দেখানো হয়, প্রাপ্তির ঘর খালি রাখা হয় না।
        partnerDue: sale.outstanding,
        partnerReceived: 0,
        partnerOutstanding: sale.outstanding,
        settlementUnknown: true,
      );
    }
    return SaleReceipt.forCashSale(sale: sale, shopName: shopName);
  }

  /// নগদ বিক্রিতে ক্রেতার কাছে বাকি (মোট - পরিশোধ)।
  double get cashOutstanding =>
      isEmi ? 0 : (totalPrice - amountPaid).clamp(0, 1e12);

  // ---------------- বাংলা টেক্সট সারাংশ ----------------

  /// WhatsApp / SMS-এ শেয়ার করার জন্য পুরো বাংলা রসিদ।
  /// এতে বাংলা ঠিকমতো দেখায় (PDF-এর ফন্ট-সীমা এখানে নেই)।
  String toBengaliText() {
    final lines = <String>[
      'ফিরোজা এন্টারপ্রাইজ — বিক্রির রসিদ',
      'দোকান: $shopName',
      'তারিখ: ${Fmt.date(saleDate)}',
      if (customerName.isNotEmpty) 'ক্রেতা: $customerName',
      if (customerPhone.isNotEmpty) 'ক্রেতার মোবাইল: $customerPhone',
      'ব্র্যান্ড: $brandNameBn',
      if (model.isNotEmpty) 'মডেল: $model',
      if (imei.isNotEmpty) 'IMEI: $imei',
      'ধরন: ${isEmi ? 'কিস্তি (EMI)' : 'নগদ'}',
      'মোট দাম: ${Fmt.taka(totalPrice)}',
      if (isEmi) ...[
        'ডাউন পেমেন্ট (সঙ্গে সঙ্গে পাওয়া): ${Fmt.taka(amountPaid)}',
        if (partnerNameBn.isNotEmpty)
          'ফাইন্যান্স পার্টনার: $partnerNameBn',
        if (tenureMonths > 0) 'কিস্তির মেয়াদ: $tenureMonths মাস',
        if (applicationId.isNotEmpty)
          'অ্যাপ্লিকেশন / লোন আইডি: $applicationId',
        'পার্টনারের কাছ থেকে পাওনা: ${Fmt.taka(partnerDue)}',
        'ব্যাংকে এসেছে: ${Fmt.taka(partnerReceived)}',
        'এখনো বাকি (পার্টনারের কাছে): ${Fmt.taka(partnerOutstanding)}',
        if (settlementUnknown)
          'দ্রষ্টব্য: এই বিক্রির যুক্ত কিস্তি-বিক্রির রেকর্ডটি '
              'পাওয়া যায়নি, তাই পার্টনারের ব্যাংক জমার হিসাব '
              'এখানে নেই — বাকি হিসাব মোট দাম থেকে ডাউন পেমেন্ট '
              'বাদ দিয়ে ধরা হয়েছে।',
        '',
        'দ্রষ্টব্য: বাকি টাকা ফাইন্যান্স কোম্পানির কাছ থেকে '
            'দোকানের ব্যাংক অ্যাকাউন্টে আসবে। ক্রেতার কাছ থেকে '
            'কিস্তি আদায় করা ফাইন্যান্স কোম্পানির দায়িত্ব — '
            'ক্রেতার কাছে এই টাকা চাওয়া হবে না।',
      ] else ...[
        'পরিশোধ: ${Fmt.taka(amountPaid)}',
        'বাকি: ${Fmt.taka(cashOutstanding)}',
      ],
      '',
      '— ফিরোজা এন্টারপ্রাইজ',
    ];
    return lines.join('\n');
  }

  // ---------------- PDF (ইংরেজি লেবেল — ফন্ট-সীমা) ----------------

  static String _money(num v) => 'BDT ${v.toStringAsFixed(0)}';

  static String _dateLabel(DateTime d) =>
      DateFormat('dd MMM yyyy').format(d);

  static String _stamp([DateTime? now]) =>
      DateFormat('yyyyMMdd_HHmm').format(now ?? DateTime.now());

  /// ইংরেজি লেবেলের PDF রসিদ বানিয়ে temp ফাইল হিসেবে ফেরত দেয়।
  /// বাংলা লেখা নেই — pdf প্যাকেজের ডিফল্ট ফন্টে (Helvetica)
  /// বাংলা গ্লিফ নেই, আর এই প্রজেক্টে এমবেড করার মতো কোনো
  /// বাংলা ফন্ট ফাইল নেই (report_export.dart-ও একই কারণে
  /// PDF ইংরেজিতে বানায়)।
  Future<File> toPdfFile() async {
    final rows = <List<String>>[
      ['Receipt No', receiptNo],
      ['Date', _dateLabel(saleDate)],
      ['Shop', shopName],
      if (customerName.isNotEmpty) ['Customer', customerName],
      if (customerPhone.isNotEmpty) ['Customer Phone', customerPhone],
      ['Brand', brandNameEn],
      if (model.isNotEmpty) ['Model', model],
      if (imei.isNotEmpty) ['IMEI', imei],
      ['Sale Type', isEmi ? 'EMI (Installment)' : 'Cash'],
      ['Total Price', _money(totalPrice)],
      if (isEmi) ...[
        ['Down Payment (received at once)', _money(amountPaid)],
        if (partnerNameEn.isNotEmpty)
          ['Finance Partner', partnerNameEn],
        if (tenureMonths > 0)
          ['Installment Tenure', '$tenureMonths months'],
        if (applicationId.isNotEmpty)
          ['Application / Loan ID', applicationId],
        ['Receivable from Finance Company', _money(partnerDue)],
        ['Received from Company (bank)', _money(partnerReceived)],
        ['Still Pending from Company', _money(partnerOutstanding)],
        if (settlementUnknown)
          [
            'Settlement Record',
            'Linked installment record not found — bank receipts unknown; pending shown as total minus down payment.',
          ],
      ] else ...[
        ['Amount Paid', _money(amountPaid)],
        ['Balance', _money(cashOutstanding)],
      ],
    ];
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Firoza Enterprise',
              style: pw.TextStyle(
                  fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.Text('Sale Receipt',
              style: pw.TextStyle(
                  fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Generated ${_dateLabel(DateTime.now())}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.Table.fromTextArray(
            headers: const ['Item', 'Details'],
            data: rows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 10),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
            columnWidths: {
              0: const pw.FixedColumnWidth(180),
              1: const pw.FlexColumnWidth(),
            },
          ),
          pw.SizedBox(height: 14),
          if (isEmi)
            pw.Text(
              'Note: The remaining amount is receivable from the '
              'finance company into the shop bank account. '
              'Customer installment collection is the finance '
              'company\'s responsibility — the customer is NOT '
              'asked to pay this balance to the shop.',
              style: const pw.TextStyle(fontSize: 10),
            )
          else
            pw.Text(
              'Thank you for shopping at Firoza Enterprise.',
              style: const pw.TextStyle(fontSize: 10),
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            'PDF note: This PDF is in English because the PDF '
            'font has no Bengali glyphs. The full Bengali receipt '
            'is available via "Share as text".',
            style: const pw.TextStyle(
                fontSize: 9, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    final bytes = await doc.save();
    final dir = await getTemporaryDirectory();
    final safeId = receiptNo.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final shortId =
        safeId.length > 12 ? safeId.substring(0, 12) : safeId;
    final file = File(
        '${dir.path}/firoza_receipt_${shortId}_${_stamp()}.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  // ---------------- শেয়ার ----------------

  /// PDF রসিদ শেয়ার শিটে পাঠায় (WhatsApp / SMS / সেভ…)।
  Future<void> shareAsPdf() async {
    final file = await toPdfFile();
    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Firoza Enterprise — Sale Receipt',
    );
  }

  /// পুরো বাংলা রসিদ টেক্সট হিসেবে শেয়ার করে।
  Future<void> shareAsText() async {
    await Share.share(
      toBengaliText(),
      subject: 'Firoza Enterprise — বিক্রির রসিদ',
    );
  }

  /// নিচ থেকে শেয়ার অপশনের শিট খোলে: PDF (ইংরেজি) বা
  /// বাংলা টেক্সট। শেয়ার ব্যর্থ হলে SnackBar-এ জানায়।
  static Future<void> showShareSheet(
      BuildContext context, SaleReceipt receipt) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('রসিদ শেয়ার করুন',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                  'PDF-এ লেখা ইংরেজিতে হবে (ফন্টে বাংলা গ্লিফ নেই); '
                  'বাংলা রসিদ পেতে টেক্সট হিসেবে শেয়ার করুন।'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('PDF রসিদ শেয়ার করুন'),
              subtitle: const Text('PDF ফাইল — ইংরেজি লেবেল'),
              onTap: () async {
                try {
                  await receipt.shareAsPdf();
                } catch (e) {
                  if (sheetContext.mounted) {
                    ScaffoldMessenger.of(sheetContext).showSnackBar(
                      SnackBar(content: Text('রসিদ শেয়ার হয়নি: $e')),
                    );
                  }
                } finally {
                  if (sheetContext.mounted) {
                    Navigator.pop(sheetContext);
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.text_snippet_outlined),
              title: const Text('টেক্সট হিসেবে শেয়ার করুন (বাংলা)'),
              subtitle: const Text(
                  'WhatsApp / SMS-এ পুরো বাংলা রসিদ যাবে'),
              onTap: () async {
                try {
                  await receipt.shareAsText();
                } catch (e) {
                  if (sheetContext.mounted) {
                    ScaffoldMessenger.of(sheetContext).showSnackBar(
                      SnackBar(content: Text('রসিদ শেয়ার হয়নি: $e')),
                    );
                  }
                } finally {
                  if (sheetContext.mounted) {
                    Navigator.pop(sheetContext);
                  }
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
