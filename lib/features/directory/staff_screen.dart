import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/directory.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import '../../widgets/search_field.dart';
import 'add_staff_screen.dart';

/// স্টাফের তালিকা — প্রতিটি স্টাফ একটি দোকানের সঙ্গে যুক্ত
/// (shopId); দোকান না থাকলে "কোনো দোকান নয়" দেখায়।
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _S();
}

class _S extends State<StaffScreen> {
  String _query = '';

  String _shopName(TrackerProvider p, String shopId) {
    if (shopId.isEmpty) return 'কোনো দোকান নয়';
    final found = p.shops.where((s) => s.id == shopId);
    return found.isEmpty ? 'দোকান পাওয়া যায়নি' : found.first.name;
  }

  Future<void> _confirmDelete(
      BuildContext context, TrackerProvider p, StaffMember m) async {
    // প্রতিরক্ষামূলক যাচাই — বোতাম নিষ্ক্রিয় থাকলেও হ্যান্ডলার
    // থেকে মুছতে পারবে না (UI-স্তরের গেট, role_guard দেখুন)।
    if (!canCurrentUserDelete(context)) {
      showNoPermissionMessage(context);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('স্টাফ মুছবেন?'),
        content: Text('“${m.name}” মুছে যাবে।'),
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
    if (ok == true) await p.removeStaff(m.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final q = _query.trim().toLowerCase();
    final list = p.staff.where((m) {
      if (q.isEmpty) return true;
      return m.name.toLowerCase().contains(q) ||
          m.phone.contains(q) ||
          m.role.toLowerCase().contains(q) ||
          _shopName(p, m.shopId).toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('স্টাফ')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddStaffScreen()),
        ),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SearchField(
            hintText: 'স্টাফের নাম, পদবি বা দোকান দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          if (p.staff.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'এখনো কোনো স্টাফ নেই',
                subtitle: 'নিচের + বোতামে দোকানের স্টাফ যোগ করুন — '
                    'প্রত্যেকে একটি দোকানের সঙ্গে যুক্ত থাকে।',
                icon: Icons.badge_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 240,
              child: EmptyState(
                title: 'এই খোঁজায় কোনো স্টাফ নেই',
                subtitle: 'অন্য নাম বা পদবি দিয়ে খুঁজে দেখুন',
                icon: Icons.search_off_outlined,
              ),
            )
          else
            ...list.map((m) {
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      m.name.isEmpty ? '?' : m.name.trim()[0],
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(m.name),
                  subtitle: Text(
                    '${m.role.isEmpty ? 'পদবি নেই' : m.role} • '
                    '${_shopName(p, m.shopId)}'
                    '${m.phone.isNotEmpty ? '\n${m.phone}' : ''}',
                  ),
                  isThreeLine: m.phone.isNotEmpty,
                  trailing: DeleteIconButton(
                    onPressed: () => _confirmDelete(context, p, m),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => AddStaffScreen(existing: m)),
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
