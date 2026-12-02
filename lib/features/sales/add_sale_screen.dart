// প্রোভাইডারের যে সদস্যগুলো এই স্ক্রিনের দরকার (শেয়ার্ড কন্ট্রাক্ট):
//   provider.stockItems (List<StockItem>)
//   provider.salesRecords (List<SaleRecord>)
//   provider.installmentSales (List<InstallmentSale>)
//   provider.addSaleRecord(SaleRecord)
//   provider.addInstallmentSale(InstallmentSale) — EMI বিক্রিতে ডুয়াল-সেভ
//   provider.removeStockItem(String id) + provider.addStockItem(StockItem)
//       — বিক্রি হওয়া স্টক আইটেমকে "বিক্রি হয়েছে" চিহ্নিত করতে
//   provider.recalcAchievedForMonth(String month) — 'yyyy-MM'
//   provider.customers / shops / staff / retailers (List)
//   provider.upsertCustomerByPhone(String name, String phone)
//       — বিক্রির ক্রেতার id বের করতে
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/imei.dart';
import '../../core/utils/validators.dart';
import '../../data/models/installment_sale.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../scanner/imei_scanner_screen.dart';

/// নতুন বিক্রির ফর্ম — নগদ ও কিস্তি (EMI) দুই ধরনেরই।
///
/// ডুয়াল-সেভ (EMI বিক্রিতে, মনোযোগ দিয়ে পড়ুন):
/// EMI বিক্রি সংরক্ষণের সময় দুটি রেকর্ড একসঙ্গে তৈরি হয় —
/// (১) একটি SaleRecord (সব বিক্রির তালিকার জন্য) ও
/// (২) একটি InstallmentSale (পার্টনার সেটেলমেন্ট ট্র্যাক করার
/// জন্য)। দুটির সংযোগ একটিই id দিয়ে হয়:
/// SaleRecord.installmentSaleId = InstallmentSale.id।
/// InstallmentSale-এর দাম: cashPrice = emiPrice = মোট দাম,
/// downPayment = এই ফর্মে লেখা ডাউন পেমেন্ট, tenureMonths = ৬
/// (ডিফল্ট; এই ফর্মে মেয়াদ বদলানো যায় না — কিস্তি-বিক্রির
/// সম্পাদনা স্ক্রিনে বদলানো যায়), partnerApplicationId = ''
/// ও expectedSettlementDate = null (চুক্তি দেখে পরে কিস্তি
/// বিক্রির সম্পাদনা থেকে বসাতে হয়)। দুটি রেকর্ডের কোনোটিই
/// আলাদাভাবে মুছলে অন্যটি স্বয়ংক্রিয়ভাবে মোছে না — বিক্রি
/// তালিকার মুছে ফেলার নিশ্চিতকরণে সে কথা জানানো হয়।
/// নগদ বিক্রিতে শুধু SaleRecord তৈরি হয়।
class AddSaleScreen extends StatefulWidget {
  const AddSaleScreen({super.key});

  @override
  State<AddSaleScreen> createState() => _S();
}

class _S extends State<AddSaleScreen> {
  SaleType saleType = SaleType.cash;
  String brandId = 'xiaomi';
  String partnerId = 'halal_flex';
  String? selectedStockId;
  DateTime saleDate = DateTime.now();
  // ঐচ্ছিক সংযোগ — পুরোনো ক্রেতা/দোকান/স্টাফ/রিটেইলার
  // বাছলে বিক্রির রেকর্ডে তাদের id বসে; না বাছলে খালি থাকে।
  String? selectedCustomerId;
  String? selectedShopId;
  String? selectedStaffId;
  String? selectedRetailerId;

  final customPartner = TextEditingController();
  final customerName = TextEditingController();
  final customerPhone = TextEditingController();
  final model = TextEditingController();
  final imei = TextEditingController();
  final totalPrice = TextEditingController();
  final amountPaid = TextEditingController();
  final note = TextEditingController();
  String? error;
  String? imeiFieldError;

  @override
  void dispose() {
    for (final c in [
      customPartner, customerName, customerPhone, model, imei,
      totalPrice, amountPaid, note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onBrandChanged(String v) {
    setState(() {
      brandId = v;
      selectedStockId = null;
      final partners = partnersForBrand(v);
      partnerId = partners.first.id;
    });
  }

  List<StockItem> _inStockForBrand(TrackerProvider p) => p.stockItems
      .where((e) =>
          e.brandId == brandId && e.status == StockStatus.inStock)
      .toList();

  void _onStockSelected(String? stockId, TrackerProvider p) {
    if (stockId == null) {
      setState(() => selectedStockId = null);
      return;
    }
    final matches =
        p.stockItems.where((e) => e.id == stockId).toList();
    if (matches.isEmpty) return;
    final item = matches.first;
    setState(() {
      selectedStockId = stockId;
      model.text = item.model;
      imei.text = item.imei;
      imeiFieldError = null;
    });
  }

  void _onCustomerSelected(String? customerId, TrackerProvider p) {
    if (customerId == null) {
      setState(() => selectedCustomerId = null);
      return;
    }
    final matches = p.customers.where((e) => e.id == customerId).toList();
    if (matches.isEmpty) return;
    final c = matches.first;
    setState(() {
      selectedCustomerId = customerId;
      customerName.text = c.name;
      customerPhone.text = c.phone;
    });
  }

  // নাম/ফোন হাতে বদলালে বাছা ক্রেতার সঙ্গে আর না মিললে
  // সেই বাছাই ছেড়ে দেওয়া হয়।
  void _clearCustomerSelectionIfEdited(TrackerProvider p) {
    if (selectedCustomerId == null) return;
    final matches =
        p.customers.where((e) => e.id == selectedCustomerId).toList();
    if (matches.isEmpty ||
        matches.first.name != customerName.text.trim() ||
        matches.first.phone != customerPhone.text.trim()) {
      setState(() => selectedCustomerId = null);
    }
  }

  void _onShopSelected(String? shopId) {
    setState(() {
      selectedShopId = shopId;
      // দোকান বদলালে আগের স্টাফ-বাছাই আর নাও মিলতে পারে।
      selectedStaffId = null;
    });
  }
  // স্ক্যানার থেকে IMEI এলে ঘরে বসিয়ে ফর্মের আগের
  // যাচাই ও ডুপ্লিকেট গার্ডই চালানো হয় — হাতে লেখা
  // ডুপ্লিকেটের মতোই একই ভুল বার্তা দেখায়। স্ক্যান করা
  // IMEI বাছা স্টক আইটেমের সঙ্গে না মিললে সেই বাছাইও
  // ছেড়ে দেওয়া হয় (হাতে বদলানোর মতোই)।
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
      if (selectedStockId != null) {
        final matches = p.stockItems
            .where((e) => e.id == selectedStockId)
            .toList();
        if (matches.isEmpty || matches.first.imei != value) {
          selectedStockId = null;
        }
      }
    });
    if (imeiFieldError != null || value.isEmpty) return;
    final existing = <String>[
      ...p.stockItems
          .where((e) => e.id != selectedStockId)
          .map((e) => e.imei),
      ...p.salesRecords.map((e) => e.imei),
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
    if (d != null) setState(() => saleDate = d);
  }

  Future<void> _save() async {
    final p = context.read<TrackerProvider>();
    final imeiValue = imei.text.trim();
    final isEmi = saleType == SaleType.emi;

    if (customerName.text.trim().isEmpty) {
      setState(() => error = 'ক্রেতার নাম লিখুন');
      return;
    }
    if (model.text.trim().isEmpty) {
      setState(() => error = 'মোবাইলের মডেল লিখুন');
      return;
    }
    // ফোন ঐচ্ছিক, তবে লেখা থাকলে বৈধ বাংলাদেশি নম্বর হতেই
    // হবে; +880 রূপ লিখলে 01 রূপে নরমালাইজ করে সেভ হয়
    // (একই ক্রেতা দুবার তৈরি হওয়া ঠেকায়)।
    final phoneErr = validatePhone(customerPhone.text);
    if (phoneErr != null) {
      setState(() => error = phoneErr);
      return;
    }
    final phone = normalizePhone(customerPhone.text) ?? '';
    // মোট দাম: খালি / ভুল লেখা / শূন্য বা ঋণাত্মক — কোনোটাই
    // চুপচাপ ০ ধরে সেভ করা হয় না।
    final totalErr = requirePositiveAmount(totalPrice.text,
        emptyMessage: 'মোট দাম লিখুন',
        invalidMessage: 'মোট দামে শুধু সংখ্যা লিখুন',
        nonPositiveMessage: 'মোট দাম ০-এর বেশি হতে হবে');
    if (totalErr != null) {
      setState(() => error = totalErr);
      return;
    }
    final total = parseAmount(totalPrice.text)!;
    // পরিশোধের টাকা: খালি থাকলে নগদ বিক্রিতে মোট দামের সমান,
    // EMI বিক্রিতে ডাউন পেমেন্ট ০ ধরা হয়। ভুল লেখা হলে ভুল জানানো হয়।
    final paidText = amountPaid.text.trim();
    double paid;
    if (paidText.isEmpty) {
      paid = isEmi ? 0 : total;
    } else {
      final parsed = parseAmount(paidText);
      if (parsed == null) {
        setState(() => error = 'পরিশোধের টাকায় শুধু সংখ্যা লিখুন');
        return;
      }
      paid = parsed;
    }
    if (paid < 0) {
      setState(() => error = 'পরিশোধের টাকা ঋণাত্মক হতে পারে না');
      return;
    }
    if (isEmi) {
      if (paid > total) {
        setState(() =>
            error = 'ডাউন পেমেন্ট মোট দামের বেশি হতে পারে না');
        return;
      }
      if (partnerId == 'other' && customPartner.text.trim().isEmpty) {
        setState(() => error = 'পার্টনারের আসল নাম লিখুন');
        return;
      }
    } else {
      if (paid > total) {
        setState(() =>
            error = 'পরিশোধের টাকা মোট দামের বেশি হতে পারে না');
        return;
      }
      // নগদ বিক্রিতে আংশিক পরিশোধ হলে কারণ নোটে লিখতেই হয়।
      if (paid != total && note.text.trim().isEmpty) {
        setState(() => error =
            'আংশিক নগদ বিক্রি — নোটে কেন বাকি থাকল তা লিখুন');
        return;
      }
    }
    // IMEI: স্টক আইটেম বাছা থাকলে আবশ্যিক; না বাছা থাকলে
    // ঐচ্ছিক, তবে লেখা থাকলে ১৫ সংখ্যার যাচাই ও ডুপ্লিকেট গার্ড।
    if (selectedStockId != null && imeiValue.isEmpty) {
      setState(() {
        imeiFieldError = 'IMEI লিখুন (১৫ সংখ্যা)';
        error = 'স্টক থেকে বাছা ফোনের IMEI লিখুন';
      });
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
    if (imeiValue.isNotEmpty) {
      // ডুপ্লিকেট গার্ড: বাছা স্টক আইটেমটির নিজের IMEI বাদে
      // স্টক, আগের বিক্রি ও আগের কিস্তি-বিক্রির সব IMEI।
      final existing = <String>[
        ...p.stockItems
            .where((e) => e.id != selectedStockId)
            .map((e) => e.imei),
        ...p.salesRecords.map((e) => e.imei),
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

    // ক্রেতার id: বাছা ক্রেতা থাকলে তার id; না থাকলে ফোন
    // দিয়ে আপসার্ট করে id নেওয়া হয় (ফোন খালি থাকলে '')।
    // addSaleRecord পরে আবার ফোন দিয়ে আপসার্ট করে — একই
    // ফোন হলে একই id থাকে, তাই ডুপ্লিকেট হয় না।
    String customerId = selectedCustomerId ?? '';
    if (customerId.isEmpty && phone.isNotEmpty) {
      final upserted = await p.upsertCustomerByPhone(
          customerName.text.trim(), phone);
      if (upserted != null) customerId = upserted.id;
    }

    final saleRecordId = newId();
    String? installmentSaleId;

    if (isEmi) {
      // --- ডুয়াল-সেভের EMI অংশ: InstallmentSale তৈরি ---
      installmentSaleId = newId();
      final installmentSale = InstallmentSale(
        id: installmentSaleId,
        brandId: brandId,
        partnerId: partnerId,
        customPartnerName: customPartner.text.trim(),
        customerName: customerName.text.trim(),
        customerPhone: phone,
        model: model.text.trim(),
        imei: imeiValue,
        saleDate: saleDate,
        cashPrice: total,
        emiPrice: total,
        downPayment: paid,
        downPaymentMethod: 'নগদ',
        tenureMonths: 6,
        partnerApplicationId: '',
        expectedSettlementDate: null,
        note: note.text.trim(),
      );
      await p.addInstallmentSale(installmentSale);
    }

    final sale = SaleRecord(
      id: saleRecordId,
      brandId: brandId,
      model: model.text.trim(),
      imei: imeiValue,
      customerName: customerName.text.trim(),
      customerPhone: phone,
      saleDate: saleDate,
      saleType: saleType,
      totalPrice: total,
      amountPaid: paid,
      partnerId: isEmi ? partnerId : '',
      installmentSaleId: installmentSaleId ?? '',
      stockItemId: selectedStockId ?? '',
      note: note.text.trim(),
      shopId: selectedShopId ?? '',
      staffId: selectedStaffId ?? '',
      retailerId: selectedRetailerId ?? '',
      customerId: customerId,
    );
    await p.addSaleRecord(sale);

    // বাছা স্টক আইটেম থাকলে addSaleRecord-ই তাকে "বিক্রি হয়েছে"
    // চিহ্নিত করে (stockItemId দিয়ে) — এখানে আলাদা করে কিছু
    // করতে হয় না।

    // মাসের অর্জন (টার্গেট) আবার হিসাব করা — 'yyyy-MM'।
    final month =
        '${saleDate.year}-${saleDate.month.toString().padLeft(2, '0')}';
    await p.recalcAchievedForMonth(month);

    Navigator.pop(context);
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final isEmi = saleType == SaleType.emi;
    final partners = partnersForBrand(brandId);
    if (isEmi && !partners.any((e) => e.id == partnerId)) {
      partnerId = partners.first.id;
    }
    final inStock = _inStockForBrand(p);
    // দোকান বাছা থাকলে শুধু ওই দোকানের স্টাফ দেখায়।
    final staffOptions = selectedShopId == null
        ? p.staff
        : p.staff.where((e) => e.shopId == selectedShopId).toList();
    final partner =
        isEmi ? partnerById(partnerId) : null;

    return Scaffold(
      appBar: AppBar(title: const Text('নতুন বিক্রি')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<SaleType>(
            segments: const [
              ButtonSegment<SaleType>(
                value: SaleType.cash,
                icon: Icon(Icons.payments_outlined),
                label: Text('নগদ বিক্রি'),
              ),
              ButtonSegment<SaleType>(
                value: SaleType.emi,
                icon: Icon(Icons.credit_card_outlined),
                label: Text('কিস্তি (EMI)'),
              ),
            ],
            selected: {saleType},
            onSelectionChanged: (v) =>
                setState(() => saleType = v.first),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: brandId,
            decoration: _dec('ব্র্যান্ড'),
            items: kBrands
                .map((b) =>
                    DropdownMenuItem(value: b.id, child: Text(b.name)))
                .toList(),
            onChanged: (v) => _onBrandChanged(v!),
          ),
          const SizedBox(height: 12),
          if (inStock.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: selectedStockId,
              decoration: _dec('স্টক থেকে ফোন বাছুন (ঐচ্ছিক)',
                  'বাছলে মডেল ও IMEI নিজে থেকে বসবে'),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('স্টক থেকে বাছব না')),
                ...inStock.map((e) => DropdownMenuItem<String>(
                    value: e.id,
                    child: Text('${e.model} • ${e.imei}'))),
              ],
              onChanged: (v) => _onStockSelected(v, p),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: model,
            decoration: _dec('মডেল'),
            onChanged: (_) {
              // মডেল হাতে বদলালে বাছা স্টক আইটেমের সঙ্গে আর
              // না মিললে সেই বাছাই ছেড়ে দেওয়া হয়।
              if (selectedStockId != null) {
                final matches = p.stockItems
                    .where((e) => e.id == selectedStockId)
                    .toList();
                if (matches.isEmpty ||
                    matches.first.model != model.text.trim()) {
                  setState(() => selectedStockId = null);
                }
              }
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: imei,
                  keyboardType: TextInputType.number,
                  maxLength: 15,
                  decoration: _dec(
                    selectedStockId != null
                        ? 'IMEI (১৫ সংখ্যা, আবশ্যিক — স্টক থেকে বাছা হয়েছে)'
                        : 'IMEI (ঐচ্ছিক, মিলিয়ে দেখার জন্য ভালো)',
                  ).copyWith(
                    errorText: imeiFieldError,
                    counterText: '',
                  ),
                  onChanged: (v) {
                    // IMEI হাতে বদলালে বাছা স্টক আইটেমের সঙ্গে আর
                    // না মিললে সেই বাছাই ছেড়ে দেওয়া হয়।
                    if (selectedStockId != null) {
                      final matches = p.stockItems
                          .where((e) => e.id == selectedStockId)
                          .toList();
                      if (matches.isEmpty ||
                          matches.first.imei != v.trim()) {
                        setState(() => selectedStockId = null);
                      }
                    }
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
          if (p.customers.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: selectedCustomerId,
              decoration: _dec('পুরোনো ক্রেতা বাছুন (ঐচ্ছিক)',
                  'বাছলে নাম ও মোবাইল নিজে থেকে বসবে'),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('নতুন ক্রেতা')),
                ...p.customers.map((c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text(
                        '${c.name}${c.phone.isNotEmpty ? ' • ${c.phone}' : ''}'))),
              ],
              onChanged: (v) => _onCustomerSelected(v, p),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: customerName,
            decoration: _dec('ক্রেতার নাম'),
            onChanged: (_) => _clearCustomerSelectionIfEdited(p),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: customerPhone,
            keyboardType: TextInputType.phone,
            decoration: _dec('ক্রেতার মোবাইল নম্বর'),
            onChanged: (_) => _clearCustomerSelectionIfEdited(p),
          ),
          const SizedBox(height: 12),
          if (p.shops.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: selectedShopId,
              decoration: _dec('দোকান (ঐচ্ছিক)'),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('দোকান বাছব না')),
                ...p.shops.map((s) => DropdownMenuItem<String>(
                    value: s.id, child: Text(s.name))),
              ],
              onChanged: (v) => _onShopSelected(v),
            ),
            const SizedBox(height: 12),
          ],
          if (staffOptions.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: selectedStaffId,
              decoration: _dec(selectedShopId == null
                  ? 'স্টাফ (ঐচ্ছিক)'
                  : 'স্টাফ (ঐচ্ছিক) — এই দোকানের'),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('স্টাফ বাছব না')),
                ...staffOptions.map((m) => DropdownMenuItem<String>(
                    value: m.id,
                    child: Text(m.role.isEmpty
                        ? m.name
                        : '${m.name} • ${m.role}'))),
              ],
              onChanged: (v) => setState(() => selectedStaffId = v),
            ),
            const SizedBox(height: 12),
          ],
          if (p.retailers.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: selectedRetailerId,
              decoration:
                  _dec('রিটেইলার (ঐচ্ছিক)', 'রিটেইলারের মাধ্যমে বিক্রি হলে'),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('রিটেইলার নয়')),
                ...p.retailers.map((r) => DropdownMenuItem<String>(
                    value: r.id, child: Text(r.name))),
              ],
              onChanged: (v) => setState(() => selectedRetailerId = v),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: totalPrice,
            keyboardType: TextInputType.number,
            decoration: _dec('মোট দাম (৳)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: amountPaid,
            keyboardType: TextInputType.number,
            decoration: _dec(isEmi
                ? 'ডাউন পেমেন্ট (৳) — সঙ্গে সঙ্গে পাওয়া'
                : 'পরিশোধ করা হয়েছে (৳) — খালি রাখলে মোট দামের সমান ধরা হবে'),
          ),
          if (!isEmi) ...[
            const SizedBox(height: 8),
            const Text(
              'নগদ বিক্রিতে সাধারণত পুরো দামই সঙ্গে সঙ্গে পাওয়া '
              'যায়। আংশিক পরিশোধ হলে নোটে কারণ লিখতে হবে।',
              style:
                  TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
          if (isEmi) ...[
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
            if (partner != null) ...[
              const SizedBox(height: 8),
              Text(
                '${partner.downPaymentNote} • ${partner.tenureNote}',
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
            if (partnerId == 'other') ...[
              const SizedBox(height: 12),
              TextField(
                  controller: customPartner,
                  decoration: _dec('পার্টনারের আসল নাম')),
            ],
            const SizedBox(height: 8),
            const Text(
              'কিস্তি বিক্রিতে ডাউন পেমেন্ট দোকান সঙ্গে সঙ্গে পায়; '
              'বাকি টাকা পার্টনার পরে ব্যাংকে জমা দেয়। ক্রেতার '
              'কাছ থেকে কিস্তি আদায় করা ফাইন্যান্স কোম্পানির '
              'দায়িত্ব — এই অ্যাপে ক্রেতার কিস্তি আদায় রাখা হয় না।',
              style:
                  TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('বিক্রির তারিখ'),
            subtitle: Text(Fmt.date(saleDate)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: _pickSaleDate,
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
