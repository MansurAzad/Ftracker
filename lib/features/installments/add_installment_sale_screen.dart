import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/imei.dart';
import '../../core/utils/validators.dart';
import '../../data/models/installment_sale.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../scanner/imei_scanner_screen.dart';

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

  /// ব্যবহারকারী নিজে সম্ভাব্য তারিখ বসালে/মুছলে true —
  /// তখন SLA বদলালেও আর নিজে থেকে বদলানো হয় না।
  bool _expectedManual = false;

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
    // পার্টনারের SLA সেট করা থাকলে সম্ভাব্য জমার তারিখ
    // প্রথমেই নিজে থেকে বসে যায় (ব্যবহারকারী চাইলে বদলাতে
    // পারেন)।
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _autoFillExpectedDate();
    });
  }

  /// নির্বাচিত পার্টনারের SLA (দিন) থেকে বিক্রির তারিখ +
  /// SLA = সম্ভাব্য জমার তারিখ। SLA সেট না থাকলে কিছুই
  /// বসে না (null) — বানানো তারিখ নয়। ব্যবহারকারী নিজে
  /// তারিখ বসালে/মুছলে আর নিজে থেকে বদলানো হয় না।
  void _autoFillExpectedDate() {
    if (_expectedManual) return;
    final provider = context.read<TrackerProvider>();
    final sla = provider.slaDaysForPartner(partnerId);
    final auto =
        provider.expectedSettlementDateFor(saleDate, sla);
    if (auto != expectedDate) setState(() => expectedDate = auto);
  }

  void _onPartnerChanged(String v) {
    setState(() => partnerId = v);
    _autoFillExpectedDate();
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
    _autoFillExpectedDate();
  }

  // স্ক্যানার থেকে IMEI এলে ঘরে বসিয়ে ফর্মের আগের
  // যাচাই ও ডুপ্লিকেট গার্ডই চালানো হয় — হাতে লেখা
  // ডুপ্লিকেটের মতোই একই ভুল বার্তা দেখায়।
  Future<void> _scanImei() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ImeiScannerScreen()),
    );
    if (scanned == null || !mounted) return;
    final p = context.read<TrackerProvider>();
    final value = scanned.trim();
    setState(() {
      imei.text = value;
      imeiFieldError = imeiError(value, required: false);
    });
    if (imeiFieldError != null || value.isEmpty) return;
    final existing = <String>[
      ...p.stockItems
          .where((e) =>
              e.status == StockStatus.inStock ||
              e.status == StockStatus.sold)
          .map((e) => e.imei),
      ...p.installmentSales.map((e) => e.imei),
    ];
    if (imeiExists(value, existing)) {
      setState(() {
        imeiFieldError = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
        error = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
      });
    }
  }

  Future<void> _pickSaleDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: saleDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) {
      setState(() => saleDate = d);
      _autoFillExpectedDate();
    }
  }

  Future<void> _pickExpectedDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: expectedDate ?? saleDate.add(const Duration(days: 7)),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) {
      setState(() {
        expectedDate = d;
        _expectedManual = true;
      });
    }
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
    // ফোন ঐচ্ছিক, তবে লেখা থাকলে বৈধ বাংলাদেশি নম্বর হতেই
    // হবে; +880 রূপ লিখলে 01 রূপে নরমালাইজ করে সেভ হয়।
    final phoneErr = validatePhone(customerPhone.text);
    if (phoneErr != null) {
      setState(() => error = phoneErr);
      return;
    }
    final phone = normalizePhone(customerPhone.text) ?? '';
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
    // এই পার্টনারের SLA (সেট করা থাকলে) বিক্রির সঙ্গে
    // সংরক্ষণ হয়, যাতে পরে SLA বদলালেও এই বিক্রির হিসাব
    // আগের চুক্তি অনুযায়ীই থাকে। ব্যবহারকারী তারিখ নিজে
    // না বদলে থাকলে SLA থেকে সম্ভাব্য তারিখও এখানে বসে।
    final provider = context.read<TrackerProvider>();
    final slaDays = provider.slaDaysForPartner(partnerId);
    final effectiveExpectedDate = _expectedManual
        ? expectedDate
        : (expectedDate ??
            provider.expectedSettlementDateFor(saleDate, slaDays));
    final sale = InstallmentSale(
      id: newId(),
      brandId: brandId,
      partnerId: partnerId,
      customPartnerName: customPartner.text.trim(),
      customerName: customerName.text.trim(),
      customerPhone: phone,
      model: model.text.trim(),
      imei: imei.text.trim(),
      saleDate: saleDate,
      cashPrice: _cash,
      emiPrice: _emi,
      downPayment: _down,
      downPaymentMethod: downMethod,
      tenureMonths: tenure,
      partnerApplicationId: appId.text.trim(),
      expectedSettlementDate: effectiveExpectedDate,
      partnerSlaDays: slaDays,
      note: note.text.trim(),
    );
    provider.addInstallmentSale(sale);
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
    final slaDays =
        context.watch<TrackerProvider>().slaDaysForPartner(partnerId);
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
            onChanged: (v) => _onPartnerChanged(v!),
          ),
          const SizedBox(height: 8),
          Text(
            '${partner.downPaymentNote} • ${partner.tenureNote}'
            '${slaDays == null ? '' : ' • SLA: $slaDays দিনে ব্যাংকে আসবে'}',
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: imei,
                  keyboardType: TextInputType.number,
                  maxLength: 15,
                  decoration: _dec('IMEI (ঐচ্ছিক, মিলিয়ে দেখার জন্য ভালো)')
                      .copyWith(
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
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _scanImei,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('স্ক্যান করুন'),
              ),
            ],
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
                    onPressed: () => setState(() {
                      expectedDate = null;
                      _expectedManual = true;
                    }),
                  ),
                const Icon(Icons.calendar_month_outlined),
              ],
            ),
            onTap: _pickExpectedDate,
          ),
          if (slaDays != null && !_expectedManual)
            const Text(
              'পার্টনারের SLA অনুযায়ী তারিখটি নিজে থেকে বসেছে — '
              'চাইলে ক্যালেন্ডার থেকে বদলাতে পারেন।',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            )
          else if (slaDays == null)
            const Text(
              'এই পার্টনারের SLA এখনো সেট করা হয়নি — পার্টনার '
              'পাতায় গিয়ে চুক্তি অনুযায়ী দিন বসালে নতুন বিক্রিতে '
              'তারিখ নিজে থেকেই বসবে।',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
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
