import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/policy.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import '../../widgets/search_field.dart';
import 'add_policy_screen.dart';

/// ব্র্যান্ডের পলিসি রেকর্ডের তালিকা।
/// [brandId] দিলে শুধু ওই ব্র্যান্ডের পলিসি দেখায় (ব্র্যান্ড
/// বিস্তারিত পেজ থেকে আসলে); না দিলে সব ব্র্যান্ডের পলিসি,
/// ব্র্যান্ড ফিল্টারসহ।
class PoliciesScreen extends StatefulWidget {
  final String? brandId;
  const PoliciesScreen({super.key, this.brandId});

  @override
  State<PoliciesScreen> createState() => _S();
}

class _S extends State<PoliciesScreen> {
  String _query = '';
  String? _brandFilter;

  @override
  void initState() {
    super.initState();
    _brandFilter = widget.brandId;
  }

  String _brandName(String brandId) {
    final found = kBrands.where((b) => b.id == brandId);
    return found.isEmpty ? brandId.toUpperCase() : found.first.name;
  }

  Future<void> _confirmDelete(
      BuildContext context, TrackerProvider p, Policy policy) async {
    // প্রতিরক্ষামূলক যাচাই — বোতাম নিষ্ক্রিয় থাকলেও হ্যান্ডলার
    // থেকে মুছতে পারবে না (UI-স্তরের গেট, role_guard দেখুন)।
    if (!canCurrentUserDelete(context)) {
      showNoPermissionMessage(context);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('পলিসি মুছবেন?'),
        content: Text('“${policy.title}” মুছে যাবে।'),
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
    if (ok == true) await p.removePolicy(policy.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final q = _query.trim().toLowerCase();
    final list = p.policies.where((e) {
      if (_brandFilter != null && e.brandId != _brandFilter) return false;
      if (q.isEmpty) return true;
      return e.title.toLowerCase().contains(q) ||
          e.body.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) {
        final ae = a.effectiveFrom;
        final be = b.effectiveFrom;
        if (ae == null && be == null) return b.createdAt.compareTo(a.createdAt);
        if (ae == null) return 1;
        if (be == null) return -1;
        return be.compareTo(ae);
      });

    return Scaffold(
      appBar: AppBar(
        title: Text(_brandFilter == null
            ? 'পলিসি'
            : '${_brandName(_brandFilter!)} — পলিসি'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  AddPolicyScreen(brandId: _brandFilter)),
        ),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SearchField(
            hintText: 'পলিসির শিরোনাম বা লেখা দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          if (_brandFilter == null) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _brandFilter,
              decoration: const InputDecoration(
                labelText: 'ব্র্যান্ড',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('সব ব্র্যান্ড')),
                ...kBrands.map((b) => DropdownMenuItem(
                    value: b.id, child: Text(b.name))),
              ],
              onChanged: (v) => setState(() => _brandFilter = v),
            ),
          ],
          const SizedBox(height: 12),
          if (p.policies.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'এখনো কোনো পলিসি নেই',
                subtitle: 'নিচের + বোতামে কোম্পানির দেওয়া পলিসি যোগ '
                    'করুন — শিরোনাম, লেখা ও কার্যকরের তারিখ নিজে লিখবেন।',
                icon: Icons.policy_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 240,
              child: EmptyState(
                title: 'এই খোঁজায় কোনো পলিসি নেই',
                subtitle: 'অন্য শব্দ দিয়ে খুঁজে দেখুন',
                icon: Icons.search_off_outlined,
              ),
            )
          else
            ...list.map((e) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: const Icon(Icons.policy_outlined,
                          color: AppColors.primaryDark),
                    ),
                    title: Text(e.title),
                    subtitle: Text(
                      '${_brandName(e.brandId)} • '
                      'কার্যকর: ${e.effectiveFrom == null ? 'তারিখ নেই' : Fmt.date(e.effectiveFrom!)}'
                      '${e.body.isNotEmpty ? '\n${e.body}' : ''}',
                    ),
                    isThreeLine: e.body.isNotEmpty,
                    trailing: DeleteIconButton(
                      onPressed: () => _confirmDelete(context, p, e),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              AddPolicyScreen(existing: e)),
                    ),
                  ),
                )),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
