import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/utils/formatters.dart';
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
  DateTime date = DateTime.now();
  String? error;
  bool _prefilled = false;

  @override
  void dispose() {
    amount.dispose();
    bankRef.dispose();
    note.dispose();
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
    final v = double.tryParse(amount.text) ?? 0;
    if (v <= 0) {
      setState(() => error = 'ব্যাংকে আসা টাকার পরিমাণ লিখুন');
      return;
    }
    if (v > sale.partnerOutstanding) {
      setState(() => error =
          'টাকার পরিমাণ বাকি পাওনা (${Fmt.taka(sale.partnerOutstanding)})-এর বেশি হতে পারে না');
      return;
    }
    context.read<TrackerProvider>().recordSettlementReceipt(
          widget.saleId,
          SettlementReceipt(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            amount: v,
            date: date,
            bankReference: bankRef.text.trim(),
            note: note.text.trim(),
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
