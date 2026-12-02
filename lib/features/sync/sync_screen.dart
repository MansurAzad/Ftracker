// সিঙ্ক স্ক্রিন (P2-1) — অফলাইন-ফার্স্ট ফাইল সিঙ্কের UI।
//
// দেখায়: শেষ সিঙ্কের সময়, অপেক্ষমাণ পরিবর্তনের সংখ্যা
// (আনুমানিক — SyncService-এর ডক দেখুন), সিঙ্কের অবস্থা,
// আর সংঘাতের লগ (কোন ফিল্ডে স্থানীয় / অন্য ডিভাইসের
// মান ছিল, কোনটি রাখা হয়েছে)।
//
// দুটি বোতাম:
// - "সিঙ্ক ফাইল পাঠান": বর্তমান ডেটার সিঙ্ক ফাইল তৈরি করে
//   শেয়ার শিট খোলে — সেখান থেকে WhatsApp / ইমেইল /
//   Drive-এ পাঠানো যায়।
// - "সিঙ্ক ফাইল নিন": অন্য ডিভাইস থেকে আসা JSON ফাইল
//   বেছে নিয়ে মার্জ করে — কিছু মোছে না, সংঘাতে নতুনটি
//   জেতে আর দুটো মানই লগে থাকে (SyncService-এর নিয়ম)।
//
// নেভিগেশন: এই স্ক্রিনটি More-এ যোগ করা আছে
// (more_screen.dart — "সিঙ্ক" এন্ট্রি, ব্যাকআপের মতোই
// শুধু অ্যাডমিন ও ম্যানেজার ব্যবহার করতে পারেন)।
// স্বয়ংক্রিয় Google Drive সিঙ্ক এখনো নেই — নিচে সেই
// নোটটিও দেখানো হয়।
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/backup/backup_service.dart';
import '../../data/database/app_database.dart';
import '../../data/models/sync_conflict.dart';
import '../../data/providers/tracker_provider.dart';
import '../../data/sync/sync_service.dart';
import '../../widgets/empty_state.dart';

/// ব্যাকআপ JSON-এর কী → স্ক্রিনে দেখানোর বাংলা নাম।
const _entityLabels = <String, String>{
  'targets': 'টার্গেট',
  'incentives': 'ইনসেনটিভ',
  'claims': 'ক্লেইম',
  'installmentSales': 'কিস্তি বিক্রি',
  'stockItems': 'স্টক',
  'sales': 'বিক্রি',
  'customers': 'গ্রাহক',
  'shops': 'দোকান',
  'staff': 'স্টাফ',
  'retailers': 'রিটেইলার',
  'policies': 'পলিসি',
  'auditLog': 'অডিট লগ',
  'partnerSettings': 'পার্টনার সেটিং',
  'users': 'ব্যবহারকারী',
  'cashBookEntries': 'ক্যাশ বই',
  'bankAccounts': 'ব্যাংক অ্যাকাউন্ট',
  'syncConflicts': 'সিঙ্ক সংঘাত',
};

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  bool _busy = false;
  bool _loaded = false;
  DateTime? _lastSync;
  int _pending = 0;
  SyncState _state = SyncState.neverSynced;
  List<SyncConflict> _conflicts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final last = await SyncService.lastSyncAt();
    final pending = await SyncService.pendingChangeCount();
    final state = await SyncService.syncState();
    final conflicts = await AppDatabase.instance.loadSyncConflicts();
    if (!mounted) return;
    setState(() {
      _lastSync = last;
      _pending = pending;
      _state = state;
      _conflicts = conflicts;
      _loaded = true;
    });
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _toast('কাজটি হয়নি: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _timeLabel(DateTime d) =>
      '${Fmt.date(d)} ${DateFormat('hh:mm a').format(d)}';

  Future<void> _export() async {
    return _run(() async {
      final File file = await SyncService.exportSyncFile();
      await BackupService.shareFile(
        file,
        text: 'Firoza Enterprise — সিঙ্ক ফাইল',
      );
      await _load();
      _toast('সিঙ্ক ফাইল তৈরি হয়েছে — শেয়ার করে অন্য ডিভাইসে পাঠান।');
    });
  }

  Future<void> _import() async {
    Map<String, dynamic>? json;
    try {
      json = await BackupService.pickBackupFile();
    } catch (e) {
      _toast('ফাইল পড়া যায়নি: $e');
      return;
    }
    if (json == null || !mounted) return; // ব্যবহারকারী বাতিল করেছেন
    final error = BackupService.validateBackup(json);
    if (error != null) {
      _toast(error);
      return;
    }
    final data = json['data'] as Map<String, dynamic>;
    final total = data.values
        .whereType<List>()
        .fold<int>(0, (sum, list) => sum + list.length);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('সিঙ্ক ফাইল নেবেন?'),
        content: Text(
          'এই ফাইলে মোট $total টি রেকর্ড আছে।\n\n'
          'নতুন রেকর্ড যোগ হবে, দুই জায়গায় আলাদা বদলানো '
          'রেকর্ডে নতুনটি থাকবে, আর সংঘাতের হিসাব নিচের '
          'লগে লেখা থাকবে। আপনার কোনো ডেটা মোছা হবে না।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('সিঙ্ক করুন'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    return _run(() async {
      final result = await SyncService.importSyncFile(
        json!,
        provider: context.read<TrackerProvider>(),
      );
      await _load();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('সিঙ্ক শেষ হয়েছে'),
          content: Text(
            'নতুন রেকর্ড যোগ হয়েছে: ${result.inserted} টি\n'
            'অন্য ডিভাইসের মান নেওয়া হয়েছে: ${result.updatedFromRemote} টি\n'
            'স্থানীয় মান রাখা হয়েছে: ${result.keptLocal} টি\n'
            'একই ছিল: ${result.unchanged} টি\n'
            'সংঘাত লগে লেখা হয়েছে: ${result.conflictsLogged} টি'
            '${result.skipped > 0 ? '\nবাদ দেওয়া হয়েছে: ${result.skipped} টি' : ''}',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ঠিক আছে'),
            ),
          ],
        ),
      );
    });
  }

  (String, Color, Color) _stateChip() {
    switch (_state) {
      case SyncState.neverSynced:
        return (
          'কখনো সিঙ্ক হয়নি',
          AppColors.warning,
          AppColors.warningSoft,
        );
      case SyncState.upToDate:
        return ('হালনাগাদ', AppColors.success, AppColors.successSoft);
      case SyncState.pending:
        return (
          'অপেক্ষমাণ পরিবর্তন আছে',
          AppColors.warning,
          AppColors.warningSoft,
        );
      case SyncState.conflictFound:
        return (
          'সংঘাত পাওয়া গেছে',
          AppColors.danger,
          AppColors.dangerSoft,
        );
    }
  }

  String _entityLabel(String type) => _entityLabels[type] ?? type;

  String _chosenLabel(String? chosen) {
    switch (chosen) {
      case 'remote':
        return 'অন্য ডিভাইসের মান নেওয়া হয়েছে';
      case 'local':
        return 'স্থানীয় মান রাখা হয়েছে';
      default:
        return 'মীমাংসা হয়নি';
    }
  }

  @override
  Widget build(BuildContext context) {
    final (stateLabel, stateColor, stateSoft) = _stateChip();
    return Scaffold(
      appBar: AppBar(title: const Text('সিঙ্ক')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: AppSpacing.page,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_busy) const SizedBox(height: 12),
                  // ---- অবস্থা ----
                  Card(
                    child: Padding(
                      padding: AppSpacing.card,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: stateSoft,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  stateLabel,
                                  style: TextStyle(
                                    color: stateColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _lastSync == null
                                ? 'শেষ সিঙ্ক: এখনো একবারও সিঙ্ক হয়নি'
                                : 'শেষ সিঙ্ক: ${_timeLabel(_lastSync!)}',
                            style: const TextStyle(fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'অপেক্ষমাণ পরিবর্তন: $_pending টি রেকর্ড',
                            style: const TextStyle(fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'সংখ্যাটি আনুমানিক — শুধু নতুন রেকর্ড গোনা '
                            'হয়; পুরোনো রেকর্ডের বদল (edit) গোনায় আসে না।',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // ---- কীভাবে সিঙ্ক করবেন ----
                  const Card(
                    child: Padding(
                      padding: AppSpacing.card,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'কীভাবে সিঙ্ক করবেন',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          SizedBox(height: 8),
                          Text(
                            '১) এই ডিভাইস থেকে "সিঙ্ক ফাইল পাঠান" দিয়ে '
                            'ফাইলটি WhatsApp / ইমেইল / Drive-এ পাঠান।\n'
                            '২) অন্য ডিভাইসে "সিঙ্ক ফাইল নিন" দিয়ে ফাইলটি নিন।\n'
                            '৩) উল্টো দিকেও একইভাবে ফাইল পাঠালে দুই ডিভাইস '
                            'এক হয়ে যাবে।\n\n'
                            'দুই জায়গায় একই রেকর্ড আলাদা বদলে থাকলে নতুনটি '
                            'থাকবে, আর পুরোনো মান সংঘাতের লগে থেকে যাবে। '
                            'সিঙ্কে আপনার কোনো ডেটা মোছা হয় না।',
                          ),
                          SizedBox(height: 8),
                          Text(
                            'স্বয়ংক্রিয় Google Drive সিঙ্ক এখনো নেই — '
                            'আপাতত ফাইল পাঠিয়েই সিঙ্ক করতে হবে।',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : _export,
                    icon: const Icon(Icons.upload_outlined),
                    label: const Text('সিঙ্ক ফাইল পাঠান'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _import,
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('সিঙ্ক ফাইল নিন'),
                  ),
                  const SizedBox(height: 20),
                  // ---- সংঘাতের লগ ----
                  Row(
                    children: [
                      const Text(
                        'সংঘাতের লগ',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_conflicts.length} টি',
                        style: const TextStyle(
                            color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_conflicts.isEmpty)
                    const EmptyState(
                      title: 'কোনো সংঘাত নেই',
                      subtitle:
                          'দুই ডিভাইসে একই রেকর্ড আলাদা বদলালে সেই '
                          'হিসাব এখানে দেখাবে — কোন মানটি রাখা হয়েছে, সহ।',
                      icon: Icons.sync_outlined,
                    )
                  else
                    ..._conflicts.take(50).map((c) {
                      final chosenColor = c.chosen == 'remote'
                          ? AppColors.info
                          : c.chosen == 'local'
                              ? AppColors.success
                              : AppColors.danger;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${_entityLabel(c.entityType)}'
                                      '${c.fieldName == 'record' ? '' : ' • ${c.fieldName}'}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: chosenColor.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      _chosenLabel(c.chosen),
                                      style: TextStyle(
                                        color: chosenColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'স্থানীয়: ${c.localValue.isEmpty ? '—' : c.localValue}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'অন্য ডিভাইস: ${c.remoteValue.isEmpty ? '—' : c.remoteValue}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                Fmt.date(c.createdAt),
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  if (_conflicts.length > 50)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'সাম্প্রতিক ৫০টি দেখানো হচ্ছে।',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
