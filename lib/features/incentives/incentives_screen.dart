import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/empty_state.dart';
import 'add_incentive_screen.dart';
class IncentivesScreen extends StatelessWidget {
  const IncentivesScreen({super.key});
  @override Widget build(BuildContext context){ final p=context.watch<TrackerProvider>(); return Scaffold(appBar: AppBar(title: const Text('ইনসেনটিভ')), floatingActionButton: FloatingActionButton.extended(onPressed:()=> Navigator.push(context, MaterialPageRoute(builder:_=> const AddIncentiveScreen())), icon: const Icon(Icons.add), label: const Text('যোগ করুন')), body: p.incentives.isEmpty ? const EmptyState(title:'কোনো ইনসেনটিভ যোগ হয়নি', subtitle:'রিটেইলার, ব্র্যান্ড শপ বা ডিলার হাউসের ইনসেনটিভ যোগ করুন') : ListView.builder(padding: const EdgeInsets.all(16), itemCount:p.incentives.length, itemBuilder:(_,i){ final e=p.incentives[i]; return Card(child: ListTile(title: Text(e.title), subtitle: Text('${e.brandId.toUpperCase()} • ${e.type.labelBn} • ${e.period}'), trailing: Text(Fmt.taka(e.amountPerUnit)))); })); }
}
