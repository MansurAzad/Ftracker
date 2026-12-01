import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/empty_state.dart';
class ClaimsScreen extends StatelessWidget {
  const ClaimsScreen({super.key});
  @override Widget build(BuildContext context){ final p=context.watch<TrackerProvider>(); return Scaffold(appBar: AppBar(title: const Text('ক্লেইম')), body: p.claims.isEmpty ? const EmptyState(title:'কোনো ক্লেইম নেই', subtitle:'ইনসেনটিভ পাওনা হলে এখানে ক্লেইম হিসেবে দেখা যাবে', icon: Icons.receipt_long_outlined) : ListView.builder(padding: const EdgeInsets.all(16), itemCount:p.claims.length, itemBuilder:(_,i){ final c=p.claims[i]; return Card(child: ListTile(title: Text(c.title), subtitle: Text('${c.brandId.toUpperCase()} • ${c.status.labelBn}'), trailing: Text(Fmt.taka(c.amount)))); })); }
}
