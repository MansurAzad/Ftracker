import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
class AddIncentiveScreen extends StatefulWidget { const AddIncentiveScreen({super.key}); @override State<AddIncentiveScreen> createState()=> _S(); }
class _S extends State<AddIncentiveScreen> {
  String brandId='tecno'; IncentiveType type=IncentiveType.retailer; final title=TextEditingController(); final amount=TextEditingController(); final period=TextEditingController(); final note=TextEditingController();
  @override Widget build(BuildContext context)=> Scaffold(appBar: AppBar(title: const Text('নতুন ইনসেনটিভ')), body: ListView(padding: const EdgeInsets.all(16), children:[
    DropdownButtonFormField<String>(value:brandId, decoration: const InputDecoration(labelText:'ব্র্যান্ড', border: OutlineInputBorder()), items:kBrands.map((b)=> DropdownMenuItem(value:b.id, child: Text(b.name))).toList(), onChanged:(v)=> setState(()=> brandId=v!)),
    const SizedBox(height:12), DropdownButtonFormField<IncentiveType>(value:type, decoration: const InputDecoration(labelText:'ধরন', border: OutlineInputBorder()), items:IncentiveType.values.map((t)=> DropdownMenuItem(value:t, child: Text('${t.labelBn} (${t.labelEn})'))).toList(), onChanged:(v)=> setState(()=> type=v!)),
    const SizedBox(height:12), TextField(controller:title, decoration: const InputDecoration(labelText:'শিরোনাম', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller:amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'প্রতি ইউনিটে টাকা (৳)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller:period, decoration: const InputDecoration(labelText:'সময়কাল (যেমন: ডিসেম্বর ২০২৬)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller:note, maxLines:3, decoration: const InputDecoration(labelText:'পলিসি নোট', border: OutlineInputBorder())),
    const SizedBox(height:20), FilledButton(onPressed:(){ if(title.text.trim().isEmpty) return; context.read<TrackerProvider>().addIncentive(IncentiveRule(id:DateTime.now().millisecondsSinceEpoch.toString(), brandId:brandId, title:title.text.trim(), type:type, amountPerUnit:double.tryParse(amount.text)??0, period:period.text.trim(), policyNote:note.text.trim())); Navigator.pop(context); }, child: const Text('সংরক্ষণ করুন'))
  ]));
}
