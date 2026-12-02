import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../data/models/cash_book_entry.dart';
import '../../data/providers/tracker_provider.dart';

/// ক্যাশ বইয়ের লাইন যোগ / সম্পাদনা করার ফর্ম — তারিখ,
/// ধরন (জমা/খরচ), বিভাগ (ব্র্যান্ড বা অন্যান্য), টাকা,
/// নোট, ব্যাংক-ডিপোজিট চিহ্ন ও ঐচ্ছিক লিংক।
/// কোনো বানানো তথ্য নেই — সব ব্যবহারকারী লিখবেন।
class AddCashBookEntryScreen extends StatefulWidget {
  final CashBookEntry? existing;
  final DateTime? initialDate;
  const AddCashBookEntryScreen(
      {super.key, this.existing, this.initialDate});

  @override
  State<AddCashBookEntryScreen> createState() => _S();
}

class _S extends State<AddCashBookEntryScreen> {
  late DateTime entryDate;
  late CashBookEntryType type;
  late String category;
  final amount = TextEditingController();
  final note = TextEditingController();
  final linkedSaleId = TextEditingController();
  final linkedReceiptId = TextEditingController();
  bool isBankDeposit = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    entryDate = e?.entryDate ??
        widget.initialDate ??
        DateTime.now();
    type = e?.type ?? CashBookEntryType.joma;
    category = e?.category ?? kBrands.first.id;
    if (e != null) {
      amount.text = e.amount.toString();
      note.text = e.note;
      linkedSaleId.text = e.linkedSaleId ?? '';
      linkedReceiptId.text = e.linkedReceiptId ?? '';
      isBankDeposit = e.isBankDeposit;
    }
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    linkedSaleId.dispose();
    linkedReceiptId.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: entryDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (d != null) setState(() => entryDate = d);
  }

  Future<void> _save() async {
    final parsed = int.tryParse(amount.text.trim());
    if (parsed == null || parsed <= 0) {
      setState(() => error = 'সঠিক টাকার অঙ্ক লিখুন (০-এর বেশি)');
      return;
    }
    final p = context.read<TrackerProvider>();
    final e = widget.existing;
    final entry = CashBookEntry(
      id: e?.id ?? newId(),
      entryDate: DateTime(
          entryDate.year, entryDate.month, entryDate.day),
      type: type,
      category: category,
      amount: parsed,
      note: note.text.trim(),
      isBankDeposit: isBankDeposit,
      linkedSaleId:
          linkedSaleId.text.trim().isEmpty ? null : linkedSaleId.text.trim(),
      linkedReceiptId: linkedReceiptId.text.trim().isEmpty
          ? null
          : linkedReceiptId.text.trim(),
      createdAt: e?.createdAt ?? DateTime.now(),
    );
    if (e == null) {
      await p.addCashBookEntry(entry);
    } else {
      await p.updateCashBookEntry(entry);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(
          title: Text(isEdit ? 'লাইন সম্পাদনা' : 'নতুন জমা / খরচ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('তারিখ'),
            subtitle: Text(Fmt.date(entryDate)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: _pickDate,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<CashBookEntryType>(
            value: type,
            decoration: _dec('ধরন'),
            items: CashBookEntryType.values
                .map((t) => DropdownMenuItem(
                    value: t, child: Text(t.labelBn)))
                .toList(),
            onChanged: (v) => setState(() => type = v!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: category,
            decoration: _dec('বিভাগ (ব্র্যান্ড)'),
            items: [
              ...kBrands.map((b) => DropdownMenuItem(
                  value: b.id, child: Text(b.name))),
              const DropdownMenuItem<String>(
                  value: 'other', child: Text('অন্যান্য')),
            ],
            onChanged: (v) => setState(() => category = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: amount,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly
            ],
            decoration: _dec('টাকা (৳)', 'যেমন ৫০০০'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            decoration: _dec('নোট (ঐচ্ছিক)',
                'যেমন: দোকান ভাড়া, কর্মচারীর বেতন'),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ব্যাংক ডিপোজিট'),
            subtitle: const Text(
                'টাকা ব্যাংকে জমা দেওয়া হলে টিক দিন — '
                'এটি খরচের হিসাবে ধরা হবে না'),
            value: isBankDeposit,
            onChanged: (v) =>
                setState(() => isBankDeposit = v ?? false),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: linkedSaleId,
            decoration: _dec('যুক্ত বিক্রির ID (ঐচ্ছিক)',
                'কোনো বিক্রির সঙ্গে যুক্ত থাকলে তার ID'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: linkedReceiptId,
            decoration: _dec('যুক্ত রিসিটের ID (ঐচ্ছিক)',
                'কোনো সেটেলমেন্ট রিসিটের সঙ্গে যুক্ত থাকলে তার ID'),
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
