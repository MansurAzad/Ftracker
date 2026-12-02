import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/validators.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';

/// নতুন ইনসেনটিভ নিয়ম যোগ করা — আর [rule] দিলে সেই
/// নিয়মটিই সম্পাদনা করা হয় (একই id-তে আবার সেভ হয়,
/// নতুন নিয়ম তৈরি হয় না)।
class AddIncentiveScreen extends StatefulWidget {
  final IncentiveRule? rule;
  const AddIncentiveScreen({super.key, this.rule});
  @override State<AddIncentiveScreen> createState()=> _S();
}
class _S extends State<AddIncentiveScreen> {
  String brandId='tecno'; IncentiveType type=IncentiveType.retailer; final title=TextEditingController(); final amount=TextEditingController(); final period=TextEditingController(); final note=TextEditingController();
  String? error;

  bool get _isEdit => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    if (r != null) {
      brandId = r.brandId;
      type = r.type;
      title.text = r.title;
      amount.text = r.amountPerUnit == 0
          ? ''
          : (r.amountPerUnit % 1 == 0
              ? r.amountPerUnit.toStringAsFixed(0)
              : r.amountPerUnit.toString());
      period.text = r.period;
      note.text = r.policyNote;
    }
  }

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    period.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty) {
      setState(() => error = 'শিরোনাম লিখুন');
      return;
    }
    // প্রতি ইউনিটের টাকা: খালি ঘর বা ভুল লেখা চুপচাপ ০ ধরে
    // সেভ করা হয় না — ০ হলে ০-ই লিখতে হবে।
    final amountErr = requireNonNegativeAmount(amount.text,
        emptyMessage: 'প্রতি ইউনিটে টাকা লিখুন (০ হলে ০ লিখুন)');
    if (amountErr != null) {
      setState(() => error = amountErr);
      return;
    }
    final rule = IncentiveRule(
      id: widget.rule?.id ?? newId(),
      brandId: brandId,
      title: title.text.trim(),
      type: type,
      amountPerUnit: parseAmount(amount.text)!,
      period: period.text.trim(),
      policyNote: note.text.trim(),
    );
    final p = context.read<TrackerProvider>();
    try {
      if (_isEdit) {
        // প্রোভাইডারে আলাদা update মেথড নেই — তাই পুরোনো
        // নিয়মটি মুছে একই id-তে নতুন মান সেভ করা হয়
        // (removeIncentive + addIncentive — দুটোই পাবলিক API)।
        // সেভের পর নিয়মটি তালিকার শেষে চলে যায়।
        await p.removeIncentive(widget.rule!.id);
        await p.addIncentive(rule);
      } else {
        await p.addIncentive(rule);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(p.lastDatabaseError ??
              'ডাটাবেজ খোলা যায়নি — ডেটা সেভ হবে না'),
        ));
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override Widget build(BuildContext context)=> Scaffold(appBar: AppBar(title: Text(_isEdit ? 'ইনসেনটিভ সম্পাদনা' : 'নতুন ইনসেনটিভ')), body: ListView(padding: const EdgeInsets.all(16), children:[
    DropdownButtonFormField<String>(value:brandId, decoration: const InputDecoration(labelText:'ব্র্যান্ড', border: OutlineInputBorder()), items:kBrands.map((b)=> DropdownMenuItem(value:b.id, child: Text(b.name))).toList(), onChanged:(v)=> setState(()=> brandId=v!)),
    const SizedBox(height:12), DropdownButtonFormField<IncentiveType>(value:type, decoration: const InputDecoration(labelText:'ধরন', border: OutlineInputBorder()), items:IncentiveType.values.map((t)=> DropdownMenuItem(value:t, child: Text('${t.labelBn} (${t.labelEn})'))).toList(), onChanged:(v)=> setState(()=> type=v!)),
    const SizedBox(height:12), TextField(controller:title, decoration: const InputDecoration(labelText:'শিরোনাম', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller:amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'প্রতি ইউনিটে টাকা (৳)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller:period, decoration: const InputDecoration(labelText:'সময়কাল (যেমন: ডিসেম্বর ২০২৬)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller:note, maxLines:3, decoration: const InputDecoration(labelText:'পলিসি নোট', border: OutlineInputBorder())),
    if (error != null) ...[
      const SizedBox(height:12),
      Text(error!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
    ],
    const SizedBox(height:20), FilledButton(onPressed:_save, child: Text(_isEdit ? 'পরিবর্তন সংরক্ষণ করুন' : 'সংরক্ষণ করুন'))
  ]));
}
