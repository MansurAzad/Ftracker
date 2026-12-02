import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/directory.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import '../../widgets/search_field.dart';
import 'add_retailer_screen.dart';

/// রিটেইলারের তালিকা — দোকান থেকে মোবাইল নিয়ে বিক্রি করা
/// খুচরা বিক্রেতা; রিটেইলার-চ্যানেলের ইনসেনটিভের হিসাবের জন্য।
class RetailersScreen extends StatefulWidget {
  const RetailersScreen({super.key});

  @override
  State<RetailersScreen> createState() => _S();
}

class _S extends State<RetailersScreen> {
  String _query = '';

  Future<void> _confirmDelete(
      BuildContext context, TrackerProvider p, Retailer r) async {
    // প্রতিরক্ষামূলক যাচাই — বোতাম নিষ্ক্রিয় থাকলেও হ্যান্ডলার
    // থেকে মুছতে পারবে না (UI-স্তরের গেট, role_guard দেখুন)।
    if (!canCurrentUserDelete(context)) {
      showNoPermissionMessage(context);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('রিটেইলার মুছবেন?'),
        content: Text('“${r.name}” মুছে যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok == true) await p.removeRetailer(r.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final q = _query.trim().toLowerCase();
    final list = p.retailers.where((r) {
      if (q.isEmpty) return true;
      return r.name.toLowerCase().contains(q) ||
          r.phone.contains(q) ||
          r.shop.toLowerCase().contains(q) ||
          r.area.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('রিটেইলার')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddRetailerScreen()),
        ),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SearchField(
            hintText: 'রিটেইলারের নাম, দোকান বা এলাকা দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          if (p.retailers.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'এখনো কোনো রিটেইলার নেই',
                subtitle: 'নিচের + বোতামে রিটেইলার যোগ করুন — যারা '
                    'দোকান থেকে মোবাইল নিয়ে বিক্রি করেন।',
                icon: Icons.storefront_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 240,
              child: EmptyState(
                title: 'এই খোঁজায় কোনো রিটেইলার নেই',
                subtitle: 'অন্য নাম বা এলাকা দিয়ে খুঁজে দেখুন',
                icon: Icons.search_off_outlined,
              ),
            )
          else
            ...list.map((r) {
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      r.name.isEmpty ? '?' : r.name.trim()[0],
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(r.name),
                  subtitle: Text(
                    '${r.shop.isEmpty ? 'দোকানের নাম নেই' : r.shop}'
                    '${r.area.isNotEmpty ? ' • ${r.area}' : ''}'
                    '${r.phone.isNotEmpty ? '\n${r.phone}' : ''}',
                  ),
                  isThreeLine: r.phone.isNotEmpty,
                  trailing: DeleteIconButton(
                    onPressed: () => _confirmDelete(context, p, r),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => AddRetailerScreen(existing: r)),
                  ),
                ),
              );
            }),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
