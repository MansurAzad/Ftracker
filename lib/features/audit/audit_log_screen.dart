import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/policy.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';

/// অডিট লগ — কে, কখন, কোন রেকর্ডে কী করলো (তৈরি / বদল /
/// মোছা)। নতুন সারি আগে। entity type অনুযায়ী ফিল্টার করা যায়।
/// লগ append-only: এখান থেকে মোছা বা বদলানো যায় না।
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _S();
}

class _S extends State<AuditLogScreen> {
  /// null = সব ধরন; নইলে শুধু ওই entityType দেখায়।
  String? _entityFilter;

  static const _entityLabels = <String, String>{
    'target': 'টার্গেট',
    'incentive': 'ইনসেনটিভ',
    'claim': 'ক্লেইম',
    'installment_sale': 'কিস্তি বিক্রি',
    'receipt': 'ব্যাংক রিসিট',
    'stock': 'স্টক',
    'sale': 'বিক্রি',
    'customer': 'গ্রাহক',
    'shop': 'দোকান',
    'staff': 'স্টাফ',
    'retailer': 'রিটেইলার',
    'policy': 'পলিসি',
    'partner_setting': 'পার্টনার সেটিং',
  };

  String _entityLabel(String type) => _entityLabels[type] ?? type;

  String _actionLabel(String action) => switch (action) {
        'create' => 'তৈরি',
        'update' => 'বদল',
        'delete' => 'মোছা',
        _ => action,
      };

  Color _actionColor(String action) => switch (action) {
        'create' => AppColors.success,
        'update' => AppColors.info,
        'delete' => AppColors.danger,
        _ => AppColors.textSecondary,
      };

  IconData _actionIcon(String action) => switch (action) {
        'create' => Icons.add_circle_outline,
        'update' => Icons.edit_outlined,
        'delete' => Icons.delete_outline,
        _ => Icons.history_outlined,
      };

  String _timeLabel(DateTime d) => DateFormat('hh:mm a').format(d);

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    // নতুন সারি আগে — createdAt DESC (provider ইতিমধ্যে
    // নতুন আগে রাখে, তবু তারিখ ধরে নিশ্চিত করা হলো)।
    final all = [...p.auditLog]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final types = all.map((e) => e.entityType).toSet().toList()
      ..sort();
    final shown = _entityFilter == null
        ? all
        : all.where((e) => e.entityType == _entityFilter).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('অডিট লগ')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('সব (${all.length})'),
                      selected: _entityFilter == null,
                      onSelected: (_) =>
                          setState(() => _entityFilter = null),
                    ),
                  ),
                  ...types.map((t) {
                    final count =
                        all.where((e) => e.entityType == t).length;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${_entityLabel(t)} ($count)'),
                        selected: _entityFilter == t,
                        onSelected: (_) =>
                            setState(() => _entityFilter = t),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          Expanded(
            child: all.isEmpty
                ? const EmptyState(
                    title: 'এখনো কোনো অডিট লগ নেই',
                    subtitle: 'কোনো রেকর্ড তৈরি, বদল বা মোছা হলে '
                        'তার হিসাব এখানে আসবে।',
                    icon: Icons.history_outlined,
                  )
                : shown.isEmpty
                    ? const Center(
                        child: Text(
                            'এই ধরনের কোনো লগ নেই'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final e = shown[i];
                          final color = _actionColor(e.action);
                          return Card(
                            child: ListTile(
                              leading: Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.12),
                                  borderRadius:
                                      BorderRadius.circular(10),
                                ),
                                child: Icon(_actionIcon(e.action),
                                    color: color, size: 20),
                              ),
                              title: Text(
                                '${_entityLabel(e.entityType)} — '
                                '${_actionLabel(e.action)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              subtitle: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  if (e.detail.isNotEmpty)
                                    Text(e.detail),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${Fmt.date(e.createdAt)} • '
                                    '${_timeLabel(e.createdAt)} • '
                                    '${e.actor}',
                                    style: const TextStyle(
                                        color:
                                            AppColors.textSecondary,
                                        fontSize: 12),
                                  ),
                                ],
                              ),
                              isThreeLine: true,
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
