import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../data/providers/tracker_provider.dart';
class EditTargetScreen extends StatefulWidget { final BrandInfo brand; const EditTargetScreen({super.key, required this.brand}); @override State<EditTargetScreen> createState()=> _S(); }
class _S extends State<EditTargetScreen> {
  final targetQty=TextEditingController(); final achievedQty=TextEditingController(); final targetAmt=TextEditingController(); final achievedAmt=TextEditingController();
  @override void initState(){ super.initState(); final p=context.read<TrackerProvider>(); final t=p.targets.firstWhere((e)=>e.brandId==widget.brand.id); targetQty.text=t.targetQty==0?'':t.targetQty.toString(); achievedQty.text=t.achievedQty==0?'':t.achievedQty.toString(); targetAmt.text=t.targetAmount==0?'':t.targetAmount.toStringAsFixed(0); achievedAmt.text=t.achievedAmount==0?'':t.achievedAmount.toStringAsFixed(0); }
  @override Widget build(BuildContext context)=> Scaffold(appBar: AppBar(title: Text('${widget.brand.name} - টার্গেট এডিট')), body: ListView(padding: const EdgeInsets.all(16), children:[
    TextField(controller: targetQty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'টার্গেট (পিস)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller: achievedQty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'অর্জন (পিস)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller: targetAmt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'টার্গেট টাকা (৳)', border: OutlineInputBorder())),
    const SizedBox(height:12), TextField(controller: achievedAmt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'অর্জিত টাকা (৳)', border: OutlineInputBorder())),
    const SizedBox(height:20), FilledButton(onPressed:(){ final p=context.read<TrackerProvider>(); final old=p.targets.firstWhere((e)=>e.brandId==widget.brand.id); p.updateTarget(widget.brand.id, old.copyWith(targetQty:int.tryParse(targetQty.text)??0, achievedQty:int.tryParse(achievedQty.text)??0, targetAmount:double.tryParse(targetAmt.text)??0, achievedAmount:double.tryParse(achievedAmt.text)??0)); Navigator.pop(context); }, child: const Text('সংরক্ষণ করুন'))
  ]));
}
