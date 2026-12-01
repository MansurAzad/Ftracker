import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/brand_card.dart';
import 'edit_target_screen.dart';
class TargetsScreen extends StatelessWidget {
  const TargetsScreen({super.key});
  @override Widget build(BuildContext context){ final p=context.watch<TrackerProvider>(); return Scaffold(appBar: AppBar(title: const Text('টার্গেট')), body: ListView(padding: const EdgeInsets.all(16), children: kBrands.map((b){ final t=p.targets.firstWhere((e)=>e.brandId==b.id); return GestureDetector(onLongPress:()=> Navigator.push(context, MaterialPageRoute(builder:_=> EditTargetScreen(brand:b))), child: BrandCard(brand:b, target:t, onTap:()=> Navigator.push(context, MaterialPageRoute(builder:_=> EditTargetScreen(brand:b))))); }).toList())); }
}
