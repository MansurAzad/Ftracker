import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/imei.dart';
import '../../data/models/installment_sale.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';

/// নতুন কিস্তি-বিক্রি যোগ করার ফর্ম।
/// ব্র্যান্ড বাছলে ওই ব্র্যান্ডের যাচাই করা পার্টনার আগে আসে।
class AddInstallmentSaleScreen extends StatefulWidget {
  const AddInstallmentSaleScreen({super.key});

  @override
  State<AddInstallmentSaleScreen> createState() => _S();
}

class _S extends State<AddInstallmentSaleScreen> {
  String brandId = 'xiaomi';
  String partnerId = 'halal_flex';
  String downMethod = 'নগদ';
  int tenure = 6;
  DateTime saleDate = DateTime.now();
  DateTime? expectedDate;

  final customPartner = TextEditingController();
  final customerName = TextEditingController();
  final customerPhone = TextEditingController();
  final model = TextEditingController();
  final imei = TextEditingController();
  final cashPrice = TextEditingController();
  final emiPrice = TextEditingController();
  final downPayment = TextEditingController();
  final appId = TextEditingController();
  final note = TextEditingController();
  String? error;
  String? imeiFieldError;

  @override
  void initState() {
    super.initState();
    cashPrice.addListener(_refresh);
    emiPrice.addListener(_refresh);
    downPayment.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    for (final c in [
      customPartner, customerName, customerPhone, model, imei,
      cashPrice, emiPrice, downPayment, appId, note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _cash => double.tryParse(cashPrice.text) ?? 0;
  double get _emi => double.tryParse(emiPrice.text) ?? 0;
  double get _total => _emi > 0 ? _emi : _cash;
  double get _down => double.tryParse(downPayment.text) ?? 0;
  double get _due => (_total - _down).clamp(0, 1e12);

  void _onBrandChanged(String v) {
    setState(() {
      brandId = v;
      final partners = partnersForBrand(v);
      partnerId = partners.first.id;
    });
  }

  Future<void> _pickSaleDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: saleDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => saleDate = d);
  }

  Future<void> _pickExpectedDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: expectedDate ?? saleDate.add(const Duration(days: 7)),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => expectedDate = d);
  }

  void _save() {
    if (customerName.text.trim().isEmpty) {
      setState(() => error = 'ক্রেতার নাম লিখুন');
      return;
    }
    if (model.text.trim().isEmpty) {
      setState(() => error = 'মোবাইলের মডেল লিখুন');
      return;
    }
    // IMEI ঐচ্ছিক, তবে লেখা থাকলে ১৫ সংখ্যার হতে হবে, আর
    // আগেই স্টকে বা অন্য কোনো বিক্রিতে থাকলে সেভ করা যাবে না।
    final imeiValue = imei.text.trim();
    final imeiErr = imeiError(imeiValue, required: false);
    if (imeiErr != null) {
      setState(() {
        imeiFieldError = imeiErr;
        error = imeiErr;
      });
      return;
    }
    if (imeiValue.isNotEmpty) {
      final p = context.read<TrackerProvider>();
      final existing = <String>[
        ...p.stockItems
            .where((e) =>
                e.status == StockStatus.inStock ||
                e.status == StockStatus.sold)
            .map((e) => e.imei),
        ...p.installmentSales.map((e) => e.imei),
      ];
      if (imeiExists(imeiValue, existing)) {
        setState(() {
          imeiFieldError = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
          error = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
        });
        return;
      }
    }
    if (_total <= 0) {
      setState(() => error = 'মোবাইলের দাম লিখুন');
      return;
    }
    if (_down < 0 || _down > _total) {
      setState(
          () => error = 'ডাউন পেমেন্ট মোট দামের বেশি হতে পারে না');
      return;
    }
    if (partnerId == 'other' && customPartner.text.trim().isEmpty) {
      setState(() => error = 'পার্টনারের আসল নাম লিখুন');
      return;
    }
    final sale = InstallmentSale(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      brandId: brandId,
      partnerId: partnerId,
      customPartnerName: customPartner.text.trim(),
      customerName: customerName.text.trim(),
      customerPhone: customerPhone.text.trim(),
      model: model.text.trim(),
      imei: imei.text.trim(),
      saleDate: saleDate,
      cashPrice: _cash,
      emiPrice: _emi,
      downPayment: _down,
      downPaymentMethod: downMethod,
      tenureMonths: tenure,
      partnerApplicationId: appId.text.trim(),
      expectedSettlementDate: expectedDate,
      note: note.text.trim(),
    );
    context.read<TrackerProvider>().addInstallmentSale(sale);
    Navigator.pop(context);
  }

  InputDecoration _dec(String label, [String? hint]) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final partners = partnersForBrand(brandId);
    if (!partners.any((e) => e.id == partnerId)) {
      partnerId = partners.first.id;
    }
    final partner = partnerById(partnerId);
    final showWarning =
        partner.verification == PartnerVerification.notFound ||
            partner.verification == PartnerVerification.notEmi;

    return Scaffold(
      appBar: AppBar(title: const Text('নতুন কিস্তি বিক্রি')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            value: brandId,
            decoration: _dec('ব্র্যান্ড শপ'),
            items: kBrands
                .map((b) =>
                    DropdownMenuItem(value: b.id, child: Text(b.name)))
                .toList(),
            onChanged: (v) => _onBrandChanged(v!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: partnerId,
            decoration: _dec('ফাইন্যান্স পার্টনার'),
            items: partners
                .map((e) => DropdownMenuItem(
                    value: e.id, child: Text(e.nameBn)))
                .toList(),
            onChanged: (v) => setState(() => partnerId = v!),
          ),
          const SizedBox(height: 8),
          Text(
            '${partner.downPaymentNote} • ${partner.tenureNote}',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          if (showWarning) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Text(partner.feeNote,
                  style: const TextStyle(fontSize: 12)),
            ),
          ],
          if (partnerId == 'other') ...[
            const SizedBox(height: 12),
            TextField(
                controller: customPartner,
                decoration: _dec('পার্টনারের আসল নাম')),
          ],
          const SizedBox(height: 12),
          TextField(
              controller: customerName,
              decoration: _dec('ক্রেতার নাম')),
          const SizedBox(height: 12),
          TextField(
            controller: customerPhone,
            keyboardType: TextInputType.phone,
            decoration: _dec('ক্রেতার মোবাইল নম্বর'),
          ),
          const SizedBox(height: 12),
          TextField(controller: model, decoration: _dec('মডেল')),
          const SizedBox(height: 12),
          TextField(
            controller: imei,
            keyboardType: TextInputType.number,
            maxLength: 15,
            decoration:
                _dec('IMEI (ঐচ্ছিক, মিলিয়ে দেখার জন্য ভালো)').copyWith(
              errorText: imeiFieldError,
              counterText: '',
            ),
            onChanged: (v) {
              final e = imeiError(v, required: false);
              if (e != imeiFieldError) {
                setState(() => imeiFieldError = e);
              }
            },
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: cashPrice,
                keyboardType: TextInputType.number,
                decoration: _dec('নগদ দাম (৳)'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: emiPrice,
                keyboardType: TextInputType.number,
                decoration:
                    _dec('কিস্তির দাম (৳)', 'সমান হলে খালি রাখুন'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: downPayment,
                keyboardType: TextInputType.number,
                decoration: _dec('ডাউন পেমেন্ট (৳) — সঙ্গে সঙ্গে পাওয়া'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: downMethod,
                decoration: _dec('ডাউন পেমেন্টের মাধ্যম'),
                items: const ['নগদ', 'বিকাশ', 'নগদ + বিকাশ', 'ব্যাংক', 'কার্ড']
                    .map((e) =>
                        DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => setState(() => downMethod = v!),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.teal.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'ফাইন্যান্স কোম্পানির কাছ থেকে ব্যাংকে পাওনা: ${Fmt.taka(_due)}'
              '${_total > 0 ? '  •  ডাউন পেমেন্ট ${_down > 0 ? Fmt.percent(_down / _total * 100) : '0.0%'}' : ''}'
              '\nমনে রাখুন: ক্রেতার কাছ থেকে কিস্তি আদায় করা ফাইন্যান্স '
              'কোম্পানির দায়িত্ব — এই অ্যাপে ক্রেতার কিস্তি আদায় রাখা '
              'হয় না। এখানে শুধু দোকানের প্রাপ্তি রাখা হয়: ডাউন '
              'পেমেন্ট (সঙ্গে সঙ্গে) আর কোম্পানির ব্যাংক জমা।',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: tenure,
            decoration: _dec('ফাইন্যান্স কোম্পানির কিস্তির মেয়াদ (মাস) — শুধু চুক্তির তথ্য'),
            items: const [3, 4, 6, 8, 9, 12, 18, 24, 36]
                .map((e) =>
                    DropdownMenuItem(value: e, child: Text('$e মাস')))
                .toList(),
            onChanged: (v) => setState(() => tenure = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: appId,
            decoration:
                _dec('পার্টনার অ্যাপ্লিকেশন / লোন আইডি (ঐচ্ছিক)'),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('বিক্রির তারিখ'),
            subtitle: Text(Fmt.date(saleDate)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: _pickSaleDate,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ব্যাংকে টাকা আসার সম্ভাব্য তারিখ'),
            subtitle: Text(expectedDate == null
                ? 'বসানো হয়নি — কোনো পার্টনারই প্রকাশ্যে সময় জানায়নি; নিজের চুক্তি অনুযায়ী বসান'
                : Fmt.date(expectedDate!)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (expectedDate != null)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () =>
                        setState(() => expectedDate = null),
                  ),
                const Icon(Icons.calendar_month_outlined),
              ],
            ),
            onTap: _pickExpectedDate,
          ),
          TextField(
            controller: note,
            maxLines: 2,
            decoration: _dec('নোট (ঐচ্ছিক)'),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!,
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          FilledButton(
              onPressed: _save, child: const Text('সংরক্ষণ করুন')),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
