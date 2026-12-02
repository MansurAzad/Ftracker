import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/directory.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import '../../widgets/search_field.dart';
import 'add_shop_screen.dart';

/// দোকানের তালিকা — প্রতিটি দোকান একটি ব্র্যান্ডের সঙ্গে যুক্ত।
/// তালিকা খালি থেকে শুরু হয়; ব্যবহারকারী নিজে দোকান যোগ করেন।
class ShopsScreen extends StatefulWidget {
  const ShopsScreen({super.key});

  @override
  State<ShopsScreen> createState() => _S();
}

class _S extends State<ShopsScreen> {
  String _query = '';

  String _brandName(String brandId) {
    final found = kBrands.where((b) => b.id == brandId);
    return found.isEmpty ? 'ব্র্যান্ড নেই' : found.first.name;
  }

  /// দোকান মোছার আগে দেখা হয় এই দোকানে স্টাফ যুক্ত আছে
  /// কি না। স্টাফ থাকলে মোছা বন্ধ করে দেওয়া হয় — নইলে
  /// তাদের shopId ঝুলে থাকত (v1.4.0+5-এর ঘাটতি)। স্টাফ
  /// না সরিয়ে দোকান মোছা যায় না; আগে স্টাফদের অন্য
  /// দোকানে সরাতে বা তাদের রেকর্ড মুছতে হবে।
  Future<void> _confirmDelete(
      BuildContext context, TrackerProvider p, Shop shop) async {
    // প্রতিরক্ষামূলক যাচাই — বোতাম নিষ্ক্রিয় থাকলেও হ্যান্ডলার
    // থেকে মুছতে পারবে না (UI-স্তরের গেট, role_guard দেখুন)।
    if (!canCurrentUserDelete(context)) {
      showNoPermissionMessage(context);
      return;
    }
    final linked =
        p.staff.where((m) => m.shopId == shop.id).toList();
    if (linked.isNotEmpty) {
      final shownNames =
          linked.take(5).map((m) => m.name).join(', ');
      final extra = linked.length > 5
          ? ' এবং আরও ${linked.length - 5} জন'
          : '';
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('এই দোকান মোছা যাবে না'),
          content: Text(
            '“${shop.name}”-এ ${linked.length} জন স্টাফ যুক্ত আছে '
            '($shownNames$extra)।\n\n'
            'আগে ওই স্টাফদের অন্য দোকানে সরান বা তাদের রেকর্ড '
            'মুছে ফেলুন, তারপর দোকানটি মুছুন। স্টাফ যুক্ত থাকা '
            'অবস্থায় দোকান মুছলে তাদের দোকানের তথ্য হারিয়ে যেত।',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('বুঝেছি'),
            ),
          ],
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('দোকান মুছবেন?'),
        content: Text('“${shop.name}” মুছে যাবে। এই দোকানে কোনো '
            'স্টাফ যুক্ত নেই।'),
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
    if (ok == true) await p.removeShop(shop.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final q = _query.trim().toLowerCase();
    final list = p.shops.where((s) {
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q) ||
          s.phone.contains(q) ||
          _brandName(s.brandId).toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('দোকান')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddShopScreen()),
        ),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SearchField(
            hintText: 'দোকানের নাম, ব্র্যান্ড বা ঠিকানা দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          if (p.shops.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'এখনো কোনো দোকান নেই',
                subtitle: 'নিচের + বোতামে আপনার ব্র্যান্ড শপ যোগ করুন — '
                    'দোকান একটি ব্র্যান্ডের সঙ্গে যুক্ত থাকে।',
                icon: Icons.store_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 240,
              child: EmptyState(
                title: 'এই খোঁজায় কোনো দোকান নেই',
                subtitle: 'অন্য নাম বা ব্র্যান্ড দিয়ে খুঁজে দেখুন',
                icon: Icons.search_off_outlined,
              ),
            )
          else
            ...list.map((s) {
              final staffCount =
                  p.staff.where((m) => m.shopId == s.id).length;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: const Icon(Icons.store_outlined,
                        color: AppColors.primaryDark),
                  ),
                  title: Text(s.name),
                  subtitle: Text(
                    '${_brandName(s.brandId)}'
                    '${s.address.isNotEmpty ? ' • ${s.address}' : ''}'
                    '${s.phone.isNotEmpty ? '\n${s.phone}' : ''}'
                    '${staffCount > 0 ? '\n$staffCount জন স্টাফ' : ''}',
                  ),
                  isThreeLine:
                      s.phone.isNotEmpty || staffCount > 0,
                  trailing: DeleteIconButton(
                    onPressed: () => _confirmDelete(context, p, s),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => AddShopScreen(existing: s)),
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
