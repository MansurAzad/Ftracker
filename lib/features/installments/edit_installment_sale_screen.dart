// প্রোভাইডারের যে সদস্যগুলো এই স্ক্রিনের দরকার (শেয়ার্ড কন্ট্রাক্ট):
//   provider.stockItems (List<StockItem>)
//   provider.installmentSales (List<InstallmentSale>)
//   provider.updateInstallmentSale(InstallmentSale sale) — দেখুন নিচের দ্রষ্টব্য
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/imei.dart';
import '../../core/utils/validators.dart';
import '../../data/models/installment_sale.dart';
import '../../data/providers/tracker_provider.dart';

/// বিদ্যমান কিস্তি-বিক্রি সম্পাদনা — যোগ করার ফর্মের সব ঘর,
/// তবে ব্যাংক রিসিট এখানে সম্পাদনা করা যায় না (রিসিট
/// বিস্তারিত স্ক্রিনে যেমন আছে তেমনই থাকে)।
///
/// সংরক্ষণ সম্পর্কে (মার্জের সময় মনোযোগ দিয়ে পড়ুন):
/// এই স্ক্রিন `provider.updateInstallmentSale(updated)` কল করে।
/// v1.2.0+3-এর `addInstallmentSale` শুধু insert করে (একই id
/// থাকলেও নতুন রেকর্ড ঢোকায়) — তাই সম্পাদনায় সেটি কল করলে
/// বিক্রিটি দুবার হয়ে যেত। তাই প্রোভাইডার স্ট্রিমকে
/// `void updateInstallmentSale(InstallmentSale sale)` যোগ
/// করতেই হবে, যার আচরণ হবে: (১) একই id-র বিক্রি থাকলে সেটিকে
/// বদলে দেওয়া (replace), না থাকলে নতুন হিসেবে যোগ করা;
/// (২) SaleRecord-এর মধ্যে installmentSaleId এই বিক্রির id-র
/// সঙ্গে মিলে গেলে সেই SaleRecord-এর totalPrice, amountPaid,
/// model ও imei-ও নতুন মান দিয়ে হালনাগাদ করা; (৩) ডাটাবেজে
/// সেভ করা ও notifyListeners() ডাকা। মার্জে যদি বরং
/// `addInstallmentSale`-কেই replace semantics দেওয়া হয়,
/// তবে নিচের একটিমাত্র কল `addInstallmentSale`-তে বদলে দিলেই
/// চলবে — বাকি সব একই থাকবে।
class EditInstallmentSaleScreen extends StatefulWidget {
  final InstallmentSale sale;
  const EditInstallmentSaleScreen({super.key, required this.sale});

  @override
  State<EditInstallmentSaleScreen> createState() => _S();
}

class _S extends State<EditInstallmentSaleScreen> {
  late String brandId;
  late String partnerId;
  late String downMethod;
  late int tenure;
  late DateTime saleDate;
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
    final s = widget.sale;
    brandId = s.brandId;
    partnerId = s.partnerId;
    downMethod = s.downPaymentMethod;
    tenure = s.tenureMonths;
    saleDate = s.saleDate;
    expectedDate = s.expectedSettlementDate;
    customPartner.text = s.customPartnerName;
    customerName.text = s.customerName;
    customerPhone.text = s.customerPhone;
    model.text = s.model;
    imei.text = s.imei;
    cashPrice.text =
        s.cashPrice == 0 ? '' : s.cashPrice.toStringAsFixed(0);
    emiPrice.text =
        s.emiPrice == 0 ? '' : s.emiPrice.toStringAsFixed(0);
    downPayment.text = s.downPayment.toStringAsFixed(0);
    appId.text = s.partnerApplicationId;
    note.text = s.note;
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

  // লাইভ হিসাবের পূর্বরূপ — এখানে ভুল লেখা ০ হিসেবে দেখানো
  // হয় শুধু দেখার জন্য; সেভের সময় _save()-এ parseAmount
  // দিয়ে কঠোর যাচাই হয়, তাই ভুল লেখা ০ ধরে সেভ হয় না।
  double get _cash => parseAmount(cashPrice.text) ?? 0;
  double get _emi => parseAmount(emiPrice.text) ?? 0;
  double get _total => _emi > 0 ? _emi : _cash;
  double get _down => parseAmount(downPayment.text) ?? 0;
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
    final p = context.read<TrackerProvider>();
    final imeiValue = imei.text.trim();

    if (customerName.text.trim().isEmpty) {
      setState(() => error = 'ক্রেতার নাম লিখুন');
      return;
    }
    if (model.text.trim().isEmpty) {
      setState(() => error = 'মোবাইলের মডেল লিখুন');
      return;
    }
    // ফোন ঐচ্ছিক, তবে লেখা থাকলে বৈধ বাংলাদেশি নম্বর হতেই
    // হবে; +880 রূপ লিখলে 01 রূপে নরমালাইজ করে সেভ হয়।
    final phoneErr = validatePhone(customerPhone.text);
    if (phoneErr != null) {
      setState(() => error = phoneErr);
      return;
    }
    final phone = normalizePhone(customerPhone.text) ?? '';
    // দাম: অক্ষর লেখা থাকলে তা ০ ধরে সেভ করা হয় না —
    // নগদ/কিস্তির দাম বা ডাউন পেমেন্টে শুধু সংখ্যা চলবে।
    if (cashPrice.text.trim().isNotEmpty &&
        parseAmount(cashPrice.text) == null) {
      setState(() => error = 'নগদ দামে শুধু সংখ্যা লিখুন');
      return;
    }
    if (emiPrice.text.trim().isNotEmpty &&
        parseAmount(emiPrice.text) == null) {
      setState(() => error = 'কিস্তির দামে শুধু সংখ্যা লিখুন');
      return;
    }
    if (downPayment.text.trim().isNotEmpty &&
        parseAmount(downPayment.text) == null) {
      setState(() => error = 'ডাউন পেমেন্টে শুধু সংখ্যা লিখুন');
      return;
    }
    if (_total <= 0) {
      setState(() => error = 'মোবাইলের দাম লিখুন');
      return;
    }
    if (_down < 0) {
      setState(() => error = 'ডাউন পেমেন্ট ঋণাত্মক হতে পারে না');
      return;
    }
    if (_down > _total) {
      setState(
          () => error = 'ডাউন পেমেন্ট মোট দামের বেশি হতে পারে না');
      return;
    }
    if (partnerId == 'other' && customPartner.text.trim().isEmpty) {
      setState(() => error = 'পার্টনারের আসল নাম লিখুন');
      return;
    }
    final imeiErr = imeiError(imeiValue, required: false);
    if (imeiErr != null) {
      setState(() {
        imeiFieldError = imeiErr;
        error = imeiErr;
      });
      return;
    }
    // ডুপ্লিকেট গার্ড — সম্পাদনা করা বিক্রিটি নিজে বাদ।
    // এই বিক্রির আগের IMEI-টি স্টকে/বিক্রিতে থাকলেও সেটি
    // নিজেরই, তাই আগের মানটি তালিকা থেকে বাদ দেওয়া হয়েছে।
    if (imeiValue.isNotEmpty) {
      final originalImei = widget.sale.imei.trim();
      final existing = <String>[
        ...p.stockItems.map((e) => e.imei),
        ...p.installmentSales
            .where((e) => e.id != widget.sale.id)
            .map((e) => e.imei),
      ].where((e) => e.trim() != originalImei).toList();
      if (imeiExists(imeiValue, existing)) {
        setState(() {
          imeiFieldError = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
          error = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
        });
        return;
      }
    }

    // রিসিট আগের মতোই থাকে — এখানে রিসিট সম্পাদনা করা হয় না।
    final updated = InstallmentSale(
      id: widget.sale.id,
      brandId: brandId,
      partnerId: partnerId,
      customPartnerName: customPartner.text.trim(),
      customerName: customerName.text.trim(),
      customerPhone: phone,
      model: model.text.trim(),
      imei: imeiValue,
      saleDate: saleDate,
      cashPrice: _cash,
      emiPrice: _emi,
      downPayment: _down,
      downPaymentMethod: downMethod,
      tenureMonths: tenure,
      partnerApplicationId: appId.text.trim(),
      expectedSettlementDate: expectedDate,
      receipts: widget.sale.receipts,
      note: note.text.trim(),
    );
    p.updateInstallmentSale(updated);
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

    return Scaffold(
      appBar: AppBar(title: const Text('কিস্তি বিক্রি সম্পাদনা')),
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
            decoration: _dec('IMEI (ঐচ্ছিক, মিলিয়ে দেখার জন্য ভালো)')
                .copyWith(errorText: imeiFieldError, counterText: ''),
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
              '\nমনে রাখুন: ক্রেতার কাছ থেকে কিস্তি আদায় করা ফাইন্যান্স '
              'কোম্পানির দায়িত্ব — এই অ্যাপে ক্রেতার কিস্তি আদায় রাখা '
              'হয় না।',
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
          const SizedBox(height: 8),
          const Text(
            'ব্যাংক রিসিট এখানে সম্পাদনা করা যায় না — রিসিট যোগ '
            'বা মুছতে বিক্রির বিস্তারিত স্ক্রিন ব্যবহার করুন।',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!,
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          FilledButton(
              onPressed: _save, child: const Text('পরিবর্তন সংরক্ষণ করুন')),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
