import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/brand_card.dart';
import 'brand_detail_screen.dart';
class BrandsScreen extends StatelessWidget {
  const BrandsScreen({super.key});
  @override Widget build(BuildContext context){ final p=context.watch<TrackerProvider>(); return Scaffold(appBar: AppBar(title: const Text('সব ব্র্যান্ড (৮টি)')), body: ListView(padding: const EdgeInsets.all(16), children: kBrands.map((b)=> BrandCard(brand:b, target: p.targetFor(b.id, p.selectedMonth) ?? BrandTarget(brandId: b.id, month: p.selectedMonth), onTap:()=> Navigator.push(context, MaterialPageRoute(builder:_=> BrandDetailScreen(brand:b))))).toList())); }
}
