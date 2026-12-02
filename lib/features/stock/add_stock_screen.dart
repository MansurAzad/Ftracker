// প্রোভাইডারের যে সদস্যগুলো এই স্ক্রিনের দরকার (শেয়ার্ড কন্ট্রাক্ট):
//   provider.stockItems (List<StockItem>)
//   provider.installmentSales (List<InstallmentSale>) — IMEI ডুপ্লিকেট যাচাই
//   provider.addStockItem(StockItem)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/imei.dart';
import '../../core/utils/validators.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../scanner/imei_scanner_screen.dart';

/// স্টক-ইন ফর্ম — দোকানে নতুন মোবাইল ঢোকানো।
/// IMEI আবশ্যিক, ১৫ সংখ্যার যাচাই + ডুপ্লিকেট গার্ড;
/// কেনা দাম (cost) ভুল লেখা হলে ০ ধরে সেভ করা হয় না।
class AddStockScreen extends StatefulWidget {
  const AddStockScreen({super.key});

  @override
  State<AddStockScreen> createState() => _S();
}

class _S extends State<AddStockScreen> {
  String brandId = 'xiaomi';
  DateTime stockInDate = DateTime.now();

  final model = TextEditingController();
  final imei = TextEditingController();
  final cost = TextEditingController();
  final supplier = TextEditingController();
  String? error;
  String? imeiFieldError;

  /// কেনা দামের ঘরটি মডেলের ডিফল্ট দাম থেকে ভরা হয়েছে কি না
  /// — ভরা থাকলে ঘরের নিচে হিন্ট দেখানো হয়, আর ব্যবহারকারী
  /// নিজে ঘরটি ছুঁলেই হিন্টটি সরে যায়।
  bool _costPrefilled = false;

  /// ব্র্যান্ড + মডেল মিলে ডিফল্ট ক্রয়মূল্য থাকলে কেনা দামের
  /// ঘরে বসিয়ে দেয় — শুধু ঘরটি এখনো খালি থাকলেই, কখনো
  /// ব্যবহারকারীর লেখা মুছে নয়।
  void _maybePrefillCost() {
    if (cost.text.trim().isNotEmpty) return;
    final m = model.text.trim();
    if (m.isEmpty) return;
    final d =
        context.read<TrackerProvider>().modelDefaultCost(brandId, m);
    if (d == null) return;
    setState(() {
      cost.text =
          d.truncateToDouble() == d ? d.toInt().toString() : d.toString();
      _costPrefilled = true;
    });
  }

  @override
  void dispose() {
    model.dispose();
    imei.dispose();
    cost.dispose();
    supplier.dispose();
    super.dispose();
  }

  void _save() {
    final p = context.read<TrackerProvider>();
    final imeiValue = imei.text.trim();

    if (model.text.trim().isEmpty) {
      setState(() => error = 'মোবাইলের মডেল লিখুন');
      return;
    }
    final imeiErr = imeiError(imeiValue, required: true);
    if (imeiErr != null) {
      setState(() {
        imeiFieldError = imeiErr;
        error = imeiErr;
      });
      return;
    }
    // ডুপ্লিকেট গার্ড: স্টকের সব IMEI + আগের কিস্তি-বিক্রির IMEI।
    final existing = <String>[
      ...p.stockItems.map((e) => e.imei),
      ...p.installmentSales.map((e) => e.imei),
    ];
    if (imeiExists(imeiValue, existing)) {
      setState(() {
        imeiFieldError = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
        error = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
      });
      return;
    }
    // কেনা দাম: খালি বা ভুল লেখা হলে ০ ধরে সেভ করা হয় না।
    final costErr = requireNonNegativeAmount(cost.text,
        emptyMessage: 'কেনা দাম লিখুন (০ হলেও ০ লিখুন)',
        invalidMessage: 'কেনা দামে শুধু সংখ্যা লিখুন',
        negativeMessage: 'কেনা দাম ঋণাত্মক হতে পারে না');
    if (costErr != null) {
      setState(() => error = costErr);
      return;
    }
    final costValue = parseAmount(cost.text)!;

    final item = StockItem(
      id: newId(),
      brandId: brandId,
      model: model.text.trim(),
      imei: imeiValue,
      cost: costValue,
      supplier: supplier.text.trim(),
      stockInDate: stockInDate,
      status: StockStatus.inStock,
    );
    p.addStockItem(item);
    Navigator.pop(context);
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
      imeiFieldError = imeiError(value, required: true);
    });
    if (imeiFieldError != null) return;
    final existing = <String>[
      ...p.stockItems.map((e) => e.imei),
      ...p.installmentSales.map((e) => e.imei),
    ];
    if (imeiExists(value, existing)) {
      setState(() {
        imeiFieldError = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
        error = 'এই IMEI আগেই স্টকে/বিক্রিতে আছে';
      });
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: stockInDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => stockInDate = d);
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন স্টক যোগ করুন')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            value: brandId,
            decoration: _dec('ব্র্যান্ড'),
            items: kBrands
                .map((b) =>
                    DropdownMenuItem(value: b.id, child: Text(b.name)))
                .toList(),
            onChanged: (v) {
              setState(() => brandId = v!);
              _maybePrefillCost();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: model,
            decoration: _dec('মডেল', 'যেমন: Redmi Note 13'),
            onChanged: (_) => _maybePrefillCost(),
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
                  decoration: _dec('IMEI (১৫ সংখ্যা, আবশ্যিক)').copyWith(
                    errorText: imeiFieldError,
                    counterText: '',
                  ),
                  onChanged: (v) {
                    final e = imeiError(v, required: true);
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
          TextField(
            controller: cost,
            keyboardType: TextInputType.number,
            decoration: _dec('কেনা দাম (৳)'),
            onChanged: (_) {
              if (_costPrefilled) setState(() => _costPrefilled = false);
            },
          ),
          if (_costPrefilled) ...[
            const SizedBox(height: 4),
            const Text(
              'মডেলের ডিফল্ট ক্রয়মূল্য থেকে বসানো হয়েছে — বদলাতে পারেন',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: supplier,
            decoration: _dec('সরবরাহকারী / সাপ্লায়ার (ঐচ্ছিক)'),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('স্টকে ঢোকার তারিখ'),
            subtitle: Text(Fmt.date(stockInDate)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: _pickDate,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!,
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          FilledButton(
              onPressed: _save, child: const Text('স্টকে যোগ করুন')),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
