import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/validators.dart';
import '../../data/models/installment_sale.dart';
import '../../data/providers/tracker_provider.dart';

/// পার্টনারের টাকা ব্যাংকে এলে তার রিসিট যোগ করার ফর্ম।
/// আংশিক টাকা এলে আংশিক amount-ই লিখুন — বাকি হিসাব
/// নিজে নিজে আপডেট হবে।
class RecordReceiptScreen extends StatefulWidget {
  final String saleId;
  const RecordReceiptScreen({super.key, required this.saleId});

  @override
  State<RecordReceiptScreen> createState() => _S();
}

class _S extends State<RecordReceiptScreen> {
  final amount = TextEditingController();
  final bankRef = TextEditingController();
  final note = TextEditingController();
  final feeAmount = TextEditingController();
  final feeReason = TextEditingController();
  DateTime date = DateTime.now();
  String? error;
  bool _prefilled = false;

  /// ব্যাংক স্টেটমেন্টের সঙ্গে মিলিয়ে দেখা হয়েছে কি না।
  bool bankMatched = false;

  /// পার্টনার পরে এই টাকা ফেরত চেয়েছে / কেটে নিয়েছে কি না।
  bool clawback = false;

  /// ব্যাংক রিসিট স্লিপের ছবি/PDF-এর ফাইলের পথ
  /// (add_claim_screen.dart-এর _pickDocument-এর মতোই)।
  /// পথটি settlement_receipts টেবিলের document_path কলামে
  /// (v4) স্থায়ীভাবে জমা হয় — অ্যাপ বন্ধ করে খুললেও থাকে।
  String _documentPath = '';

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path != null && path.isNotEmpty) {
      setState(() => _documentPath = path);
    }
  }

  @override
  void dispose() {
    amount.dispose();
    bankRef.dispose();
    note.dispose();
    feeAmount.dispose();
    feeReason.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => date = d);
  }

  void _save(InstallmentSale sale) {
    // খালি / অক্ষর / শূন্য / ঋণাত্মক — কোনোটিই চুপচাপ ০ ধরে
    // সেভ হয় না; ভুল হলে বাংলা বার্তা দেখানো হয়।
    final amountErr = requirePositiveAmount(amount.text,
        emptyMessage: 'ব্যাংকে আসা টাকার পরিমাণ লিখুন',
        nonPositiveMessage:
            'ব্যাংকে আসা টাকার পরিমাণ ০-এর বেশি হতে হবে');
    if (amountErr != null) {
      setState(() => error = amountErr);
      return;
    }
    final v = parseAmount(amount.text)!;
    if (v > sale.partnerOutstanding) {
      setState(() => error =
          'টাকার পরিমাণ বাকি পাওনা (${Fmt.taka(sale.partnerOutstanding)})-এর বেশি হতে পারে না');
      return;
    }
    // ফি/কাটা ঐচ্ছিক — খালি থাকলে ০; লেখা থাকলে সংখ্যা হতে
    // হবে, ঋণাত্মক নয়, আর ব্যাংকে আসা টাকার বেশি নয়।
    final feeText = feeAmount.text.trim();
    double fee = 0;
    if (feeText.isNotEmpty) {
      final parsedFee = parseAmount(feeText);
      if (parsedFee == null) {
        setState(() => error = 'ফি/কাটা টাকায় শুধু সংখ্যা লিখুন');
        return;
      }
      if (parsedFee < 0) {
        setState(() => error = 'ফি/কাটা টাকা ঋণাত্মক হতে পারে না');
        return;
      }
      if (parsedFee > v) {
        setState(() =>
            error = 'ফি/কাটা টাকা ব্যাংকে আসা টাকার বেশি হতে পারে না');
        return;
      }
      fee = parsedFee;
    }
    context.read<TrackerProvider>().recordSettlementReceipt(
          widget.saleId,
          SettlementReceipt(
            id: newId(),
            amount: v,
            date: date,
            bankReference: bankRef.text.trim(),
            note: note.text.trim(),
            feeAmount: fee,
            feeReason: feeReason.text.trim(),
            bankMatched: bankMatched,
            clawback: clawback,
            documentPath: _documentPath,
          ),
        );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final matches =
        p.installmentSales.where((e) => e.id == widget.saleId).toList();
    if (matches.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('বিক্রিটি পাওয়া যায়নি')),
      );
    }
    final sale = matches.first;
    if (!_prefilled) {
      _prefilled = true;
      amount.text = sale.partnerOutstanding > 0
          ? sale.partnerOutstanding.toStringAsFixed(0)
          : '';
    }
    return Scaffold(
      appBar: AppBar(title: const Text('ব্যাংকে টাকা এসেছে')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${sale.model} • ${sale.customerName}\n'
              'পার্টনারের পাওনা ছিল ${Fmt.taka(sale.partnerDue)} • '
              'আগে এসেছে ${Fmt.taka(sale.partnerReceived)} • '
              'এখনো বাকি ${Fmt.taka(sale.partnerOutstanding)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'ব্যাংকে আসা টাকা (৳)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('টাকা আসার তারিখ'),
            subtitle: Text(Fmt.date(date)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: _pickDate,
          ),
          TextField(
            controller: bankRef,
            decoration: const InputDecoration(
              labelText: 'ব্যাংক রেফারেন্স / ট্রান্সফার আইডি',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: feeAmount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'ফি / কাটা টাকা (৳) — না কাটলে খালি রাখুন',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: feeReason,
            decoration: const InputDecoration(
              labelText: 'ফি/কাটার কারণ (ঐচ্ছিক) — যেমন: প্রসেসিং ফি',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 4),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ব্যাংক স্টেটমেন্টের সঙ্গে মিলিয়ে দেখেছি'),
            value: bankMatched,
            onChanged: (v) => setState(() => bankMatched = v ?? false),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ক্লব্যাক / খেলাপ — পার্টনার টাকা ফেরত চেয়েছে'),
            subtitle: const Text(
                'ক্রেতা খেলাপ করলে পার্টনার এই টাকা ফেরত চাইতে পারে — '
                'তেমন হলে এটা টিক দিন।'),
            value: clawback,
            onChanged: (v) => setState(() => clawback = v ?? false),
          ),
          TextField(
            controller: note,
            decoration: const InputDecoration(
              labelText: 'নোট (ঐচ্ছিক) — যেমন: ফি কেটে কম এসেছে',
              border: OutlineInputBorder(),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!,
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.attach_file_outlined,
                        color: AppColors.primary),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('ব্যাংক রিসিট স্লিপ (ঐচ্ছিক)',
                          style:
                              TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    TextButton.icon(
                      onPressed: _pickDocument,
                      icon: const Icon(Icons.upload_file_outlined,
                          size: 18),
                      label: Text(_documentPath.isEmpty
                          ? 'ফাইল বাছুন'
                          : 'বদলান'),
                    ),
                  ],
                ),
                if (_documentPath.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.description_outlined,
                          size: 16, color: AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _documentPath.split('/').last,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textSecondary),
                        ),
                      ),
                      IconButton(
                        tooltip: 'ডকুমেন্ট সরান',
                        icon: const Icon(Icons.close,
                            color: AppColors.danger, size: 18),
                        onPressed: () =>
                            setState(() => _documentPath = ''),
                      ),
                    ],
                  ),
                ] else
                  const Text(
                    'ব্যাংক থেকে আসা টাকার স্লিপের ছবি বা PDF যোগ করা যায়।',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
                const SizedBox(height: 4),
                const Text(
                  'নোট: শুধু ফাইলের পথ জমা হয় — ফোন থেকে ফাইলটি '
                  'মুছলে স্লিপ আর খুলবে না।',
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => _save(sale),
            child: const Text('রিসিট সংরক্ষণ করুন'),
          ),
        ],
      ),
    );
  }
}
