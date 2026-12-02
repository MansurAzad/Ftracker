import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../core/utils/formatters.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import 'add_incentive_screen.dart';

/// ইনসেনটিভ নিয়মের তালিকা — ধরন অনুযায়ী ফিল্টার
/// (সব / রিটেইলার / ব্র্যান্ড শপ / ডিলার হাউস), সম্পাদনা
/// ও নিশ্চিতকরণসহ মোছা।
class IncentivesScreen extends StatefulWidget {
  const IncentivesScreen({super.key});

  @override
  State<IncentivesScreen> createState() => _S();
}

class _S extends State<IncentivesScreen> {
  /// null = সব ধরন; নইলে শুধু ওই IncentiveType দেখায়।
  IncentiveType? _filter;

  /// নিয়মে সাপোর্টিং ডকুমেন্ট (ছবি/PDF) সংযুক্ত করে —
  /// provider-এ আলাদা update মেথড নেই, তাই সম্পাদনার
  /// মতোই পুরোনো নিয়মটি মুছে একই id-তে documentPath-সহ
  /// নতুন মান সেভ করা হয় (removeIncentive + addIncentive)।
  Future<void> _attachDocument(IncentiveRule rule) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null || path.isEmpty || !mounted) return;
    final updated = IncentiveRule(
      id: rule.id,
      brandId: rule.brandId,
      title: rule.title,
      type: rule.type,
      amountPerUnit: rule.amountPerUnit,
      period: rule.period,
      policyNote: rule.policyNote,
      documentPath: path,
    );
    final p = context.read<TrackerProvider>();
    try {
      await p.removeIncentive(rule.id);
      await p.addIncentive(updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              p.lastDatabaseError ?? 'ডকুমেন্ট সংযুক্ত করা যায়নি'),
        ));
      }
    }
  }

  /// সংরক্ষিত ডকুমেন্ট খোলে — ছবি হলে ডায়ালগে দেখায়,
  /// PDF/অন্য ফাইল হলে শেয়ার শিট দিয়ে খোলা/পাঠানো যায়।
  Future<void> _openDocument(BuildContext context, String path) async {
    final file = File(path);
    if (!await file.exists()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('ডকুমেন্ট ফাইলটি ফোনে পাওয়া যায়নি')),
        );
      }
      return;
    }
    final ext = path.split('.').last.toLowerCase();
    const imageExts = {'jpg', 'jpeg', 'png', 'gif', 'webp'};
    if (imageExts.contains(ext)) {
      await showDialog<void>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: Text(path.split('/').last),
          content: Image.file(file),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('বন্ধ করুন'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(dCtx);
                Share.shareXFiles([XFile(path)]);
              },
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text('শেয়ার করুন'),
            ),
          ],
        ),
      );
    } else {
      await Share.shareXFiles([XFile(path)]);
    }
  }

  Future<void> _delete(IncentiveRule rule) async {
    // প্রতিরক্ষামূলক যাচাই — বোতাম নিষ্ক্রিয় থাকলেও হ্যান্ডলার
    // থেকে মুছতে পারবে না (UI-স্তরের গেট, role_guard দেখুন)।
    if (!canCurrentUserDelete(context)) {
      showNoPermissionMessage(context);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ইনসেনটিভ নিয়মটি মুছে ফেলবেন?'),
        content: Text('“${rule.title}” নিয়মটি মুছে যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('না')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final p = context.read<TrackerProvider>();
    try {
      await p.removeIncentive(rule.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              p.lastDatabaseError ?? 'নিয়মটি মোছা যায়নি'),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    // মোছা — শুধু অ্যাডমিন ও ম্যানেজার; স্টাফের কাছে মুছুন
    // বোতাম নিষ্ক্রিয় থাকে, টুলটিপে বাংলায় কারণ দেখায়।
    final canDelete = canCurrentUserDelete(context);
    final all = p.incentives;
    final shown = _filter == null
        ? all
        : all.where((e) => e.type == _filter).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('ইনসেনটিভ')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const AddIncentiveScreen())),
          icon: const Icon(Icons.add),
          label: const Text('যোগ করুন')),
      body: all.isEmpty
          ? const EmptyState(
              title: 'কোনো ইনসেনটিভ যোগ হয়নি',
              subtitle:
                  'রিটেইলার, ব্র্যান্ড শপ বা ডিলার হাউসের ইনসেনটিভ যোগ করুন')
          : Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('সব'),
                        selected: _filter == null,
                        onSelected: (_) =>
                            setState(() => _filter = null),
                      ),
                      ...IncentiveType.values.map(
                        (t) => ChoiceChip(
                          label: Text(t.labelBn),
                          selected: _filter == t,
                          onSelected: (_) =>
                              setState(() => _filter = t),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: shown.isEmpty
                      ? const Center(
                          child: Text(
                              'এই ধরনের কোনো ইনসেনটিভ নিয়ম নেই'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: shown.length,
                          itemBuilder: (_, i) {
                            final e = shown[i];
                            return Card(
                              child: ListTile(
                                title: Text(e.title),
                                subtitle: Text(
                                    '${e.brandId.toUpperCase()} • ${e.type.labelBn} • ${e.period}'
                                    '${e.documentPath.isNotEmpty ? '\nডকুমেন্ট সংযুক্ত আছে' : ''}'),
                                isThreeLine: e.documentPath.isNotEmpty,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(Fmt.taka(e.amountPerUnit)),
                                    if (e.documentPath.isNotEmpty)
                                      IconButton(
                                        tooltip: 'ডকুমেন্ট দেখুন',
                                        icon: const Icon(
                                            Icons.attach_file_outlined,
                                            color: AppColors.primary),
                                        onPressed: () => _openDocument(
                                            context, e.documentPath),
                                      ),
                                    IconButton(
                                      tooltip: e.documentPath.isEmpty
                                          ? 'ডকুমেন্ট সংযুক্ত করুন'
                                          : 'ডকুমেন্ট বদলান',
                                      icon: const Icon(
                                          Icons.upload_file_outlined),
                                      onPressed: () =>
                                          _attachDocument(e),
                                    ),
                                    IconButton(
                                      tooltip: 'সম্পাদনা করুন',
                                      icon: const Icon(
                                          Icons.edit_outlined),
                                      onPressed: () =>
                                          Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                AddIncentiveScreen(
                                                    rule: e)),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: canDelete
                                          ? 'মুছুন'
                                          : 'মুছতে অ্যাডমিন বা ম্যানেজার হতে হবে',
                                      icon: const Icon(
                                          Icons.delete_outline),
                                      onPressed: canDelete
                                          ? () => _delete(e)
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
