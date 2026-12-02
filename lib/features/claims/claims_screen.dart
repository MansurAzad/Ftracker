import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/search.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import '../../widgets/search_field.dart';
import 'add_claim_screen.dart';

/// ক্লেইমের তালিকা: খোঁজা, অবস্থা অনুযায়ী ফিল্টার,
/// নতুন ক্লেইম যোগ, বিস্তারিত দেখা, অবস্থা এগিয়ে/পিছিয়ে
/// নেওয়া ও মুছে ফেলা।
class ClaimsScreen extends StatefulWidget {
  const ClaimsScreen({super.key});

  @override
  State<ClaimsScreen> createState() => _S();
}

class _S extends State<ClaimsScreen> {
  String _query = '';
  ClaimStatus? _status; // null = সব

  String _brandName(String brandId) {
    final found = kBrands.where((b) => b.id == brandId);
    return found.isEmpty ? brandId.toUpperCase() : found.first.nameBn;
  }

  Color _statusColor(ClaimStatus s) => switch (s) {
        ClaimStatus.pending => AppColors.warning,
        ClaimStatus.approved => AppColors.info,
        ClaimStatus.paid => AppColors.success,
      };

  Color _statusSoft(ClaimStatus s) => switch (s) {
        ClaimStatus.pending => AppColors.warningSoft,
        ClaimStatus.approved => AppColors.infoSoft,
        ClaimStatus.paid => AppColors.successSoft,
      };

  bool _match(Claim c) {
    if (_status != null && c.status != _status) return false;
    return matchesClaimQuery(c, _query);
  }

  void _openAdd() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddClaimScreen()),
    );
  }

  /// সংরক্ষিত ডকুমেন্ট খোলে — ছবি হলে ডায়ালগে দেখায়,
  /// PDF/অন্য ফাইল হলে শেয়ার শিট দিয়ে খোলা/পাঠানো যায়।
  /// ফাইলটি ফোনে না থাকলে জানিয়ে দেয়।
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

  void _showDetail(Claim claim) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final p = sheetContext.watch<TrackerProvider>();
        final c = p.claims.firstWhere(
          (e) => e.id == claim.id,
          orElse: () => claim,
        );
        final next = switch (c.status) {
          ClaimStatus.pending => ClaimStatus.approved,
          ClaimStatus.approved => ClaimStatus.paid,
          ClaimStatus.paid => null,
        };
        final prev = switch (c.status) {
          ClaimStatus.pending => null,
          ClaimStatus.approved => ClaimStatus.pending,
          ClaimStatus.paid => ClaimStatus.approved,
        };

        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.title,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _statusSoft(c.status),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      c.status.labelBn,
                      style: TextStyle(
                        color: _statusColor(c.status),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _row('ব্র্যান্ড', _brandName(c.brandId)),
              if (c.referenceNo.isNotEmpty)
                _row('রেফারেন্স নম্বর', c.referenceNo),
              _row('পরিমাণ', Fmt.taka(c.amount)),
              _row('তারিখ', Fmt.date(c.date)),
              if (c.documentPath.isNotEmpty) ...[
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.attach_file_outlined,
                      color: AppColors.primary),
                  title: Text(c.documentPath.split('/').last,
                      overflow: TextOverflow.ellipsis),
                  subtitle: const Text('সংযুক্ত ডকুমেন্ট'),
                  trailing: const Icon(Icons.open_in_new_outlined),
                  onTap: () =>
                      _openDocument(sheetContext, c.documentPath),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (prev != null)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          sheetContext
                              .read<TrackerProvider>()
                              .setClaimStatus(c.id, prev);
                        },
                        child: Text('ফিরিয়ে নিন: ${prev.labelBn}'),
                      ),
                    ),
                  if (prev != null && next != null)
                    const SizedBox(width: 10),
                  if (next != null)
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          sheetContext
                              .read<TrackerProvider>()
                              .setClaimStatus(c.id, next);
                        },
                        child: Text('এগিয়ে নিন: ${next.labelBn}'),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              // মোছা — শুধু অ্যাডমিন ও ম্যানেজার। স্টাফের কাছে
              // বোতাম দেখায় না, বদলে বাংলায় কারণ লেখা থাকে।
              if (canCurrentUserDelete(sheetContext))
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () async {
                      if (!canCurrentUserDelete(sheetContext)) {
                        showNoPermissionMessage(sheetContext);
                        return;
                      }
                    final confirm = await showDialog<bool>(
                      context: sheetContext,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('ক্লেইম মুছে ফেলবেন?'),
                        content: Text(
                            '“${c.title}” (${Fmt.taka(c.amount)}) মুছে '
                            'ফেলা হবে। এই কাজ ফেরানো যাবে না।'),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dCtx, false),
                            child: const Text('বাতিল'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.danger,
                            ),
                            onPressed: () =>
                                Navigator.pop(dCtx, true),
                            child: const Text('মুছে ফেলুন'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true && sheetContext.mounted) {
                      sheetContext
                          .read<TrackerProvider>()
                          .deleteClaim(c.id);
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('ক্লেইম মুছে ফেলা হয়েছে')),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_outline,
                      color: AppColors.danger),
                  label: const Text('ক্লেইম মুছে ফেলুন',
                      style: TextStyle(color: AppColors.danger)),
                ),
              )
              else
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'স্টাফ ক্লেইম মুছতে পারবেন না — অ্যাডমিন বা '
                    'ম্যানেজার দরকার।',
                    style: TextStyle(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label,
                style:
                    const TextStyle(color: AppColors.textSecondary)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _chip(ClaimStatus? value, String label, int count) {
    final selected = _status == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: selected,
        onSelected: (_) => setState(() => _status = value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final list = p.claims.where(_match).toList();
    final pending =
        p.claims.where((c) => c.status == ClaimStatus.pending).length;
    final approved =
        p.claims.where((c) => c.status == ClaimStatus.approved).length;
    final paid =
        p.claims.where((c) => c.status == ClaimStatus.paid).length;

    return Scaffold(
      appBar: AppBar(title: const Text('ক্লেইম')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        icon: const Icon(Icons.add),
        label: const Text('নতুন ক্লেইম'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SearchField(
            hintText: 'শিরোনাম, ব্র্যান্ড, রেফারেন্স নম্বর বা অবস্থা দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(null, 'সব', p.claims.length),
                _chip(ClaimStatus.pending, 'অপেক্ষমাণ', pending),
                _chip(ClaimStatus.approved, 'অনুমোদিত', approved),
                _chip(ClaimStatus.paid, 'পরিশোধিত', paid),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (p.claims.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'কোনো ক্লেইম নেই',
                subtitle: 'ইনসেনটিভ পাওনা হলে এখানে ক্লেইম হিসেবে '
                    'যোগ করুন — নিচের “নতুন ক্লেইম” বোতাম চাপুন।',
                icon: Icons.receipt_long_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 240,
              child: EmptyState(
                title: 'এই খোঁজা বা ফিল্টারে কোনো ক্লেইম নেই',
                subtitle: 'অন্য শব্দ বা অবস্থা বেছে দেখুন',
                icon: Icons.search_off_outlined,
              ),
            )
          else
            ...list.map((c) => Card(
                  child: ListTile(
                    title: Text(c.title),
                    subtitle: Text(
                      '${_brandName(c.brandId)} • ${c.status.labelBn}'
                      '${c.referenceNo.isNotEmpty ? '\n${c.referenceNo}' : ''}',
                    ),
                    isThreeLine: c.referenceNo.isNotEmpty,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (c.documentPath.isNotEmpty)
                              const Padding(
                                padding: EdgeInsets.only(right: 6),
                                child: Icon(Icons.attach_file_outlined,
                                    size: 16, color: AppColors.primary),
                              ),
                            Text(Fmt.taka(c.amount),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(Fmt.date(c.date),
                            style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12)),
                      ],
                    ),
                    onTap: () => _showDetail(c),
                  ),
                )),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
