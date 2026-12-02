import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../data/backup/backup_service.dart';
import '../../data/database/app_database.dart';
import '../../data/models/policy.dart';
import '../../data/providers/lock_provider.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';

/// ব্যাকআপ ব্যবস্থাপনা — অ্যাপে তৈরি ব্যাকআপগুলোর তালিকা
/// (তারিখ, আকার, রেকর্ড সংখ্যা), পুরোনো রেকর্ড মোছা, নতুন
/// ব্যাকআপ নেওয়া, checksum যাচাইয়ের অবস্থা, আর JSON ব্যাকআপ
/// থেকে রিস্টোর।
///
/// সীমা: .db কপি থেকে রিস্টোরের কোনো পথ অ্যাপে নেই
/// (BackupService-এ শুধু .db কপি তৈরি করা যায়, রিস্টোর
/// করা যায় না; provider-এও .db রিস্টোরের মেথড নেই) —
/// তাই .db কপি শুধু অতিরিক্ত সুরক্ষার কপি হিসেবে থাকে,
/// রিস্টোর হয় JSON ব্যাকআপ দিয়ে।
class BackupManagementScreen extends StatefulWidget {
  const BackupManagementScreen({super.key});

  @override
  State<BackupManagementScreen> createState() => _S();
}

enum _ChecksumStatus {
  unknown, // এখনো যাচাই হয়নি
  verified, // ফাইলের checksum রেকর্ডের সঙ্গে মিলেছে
  mismatch, // ফাইল নষ্ট / বদলে গেছে
  fileMissing, // backups ফোল্ডারে ফাইলটি নেই
  noChecksum, // রেকর্ডে checksum সংরক্ষিত নেই
}

class _S extends State<BackupManagementScreen> {
  bool _busy = false;
  final Map<String, _ChecksumStatus> _statuses = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _verifyAll());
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

  String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _timeLabel(DateTime d) => DateFormat('hh:mm a').format(d);

  /// রেকর্ডের ফাইলটি backups ফোল্ডারে খুঁজে checksum মিলিয়ে
  /// দেখে — JSON হলে ফাইলের ভেতরের checksum, .db হলে
  /// ফাইলের SHA-256।
  Future<_ChecksumStatus> _verifyOne(BackupRecord r) async {
    if (r.checksum.isEmpty) return _ChecksumStatus.noChecksum;
    try {
      final dir = await BackupService.backupDir();
      final file = File('${dir.path}/${r.fileName}');
      if (!await file.exists()) return _ChecksumStatus.fileMissing;
      if (r.fileName.toLowerCase().endsWith('.json')) {
        final decoded =
            jsonDecode(await file.readAsString())
                as Map<String, dynamic>;
        final stored = decoded['checksum'];
        if (stored is String && stored == r.checksum) {
          return _ChecksumStatus.verified;
        }
        return _ChecksumStatus.mismatch;
      }
      final bytes = await file.readAsBytes();
      final hash = sha256.convert(bytes).toString();
      return hash == r.checksum
          ? _ChecksumStatus.verified
          : _ChecksumStatus.mismatch;
    } catch (_) {
      return _ChecksumStatus.mismatch;
    }
  }

  Future<void> _verifyAll() async {
    final p = context.read<TrackerProvider>();
    final next = <String, _ChecksumStatus>{};
    for (final r in p.backupRecords) {
      next[r.id] = await _verifyOne(r);
    }
    if (mounted) setState(() => _statuses.addAll(next));
  }

  Future<void> _createJsonBackup(TrackerProvider p) async {
    return _run(() async {
      final file = await BackupService.createJsonBackup(
          TrackerProvider.appVersion);
      final size = await file.length();
      var checksum = '';
      var count = p.totalRecordCount;
      try {
        final decoded = jsonDecode(await file.readAsString())
            as Map<String, dynamic>;
        final stored = decoded['checksum'];
        if (stored is String) checksum = stored;
        final counts = decoded['counts'];
        if (counts is Map) {
          count = counts.values
              .whereType<num>()
              .fold<int>(0, (s, v) => s + v.toInt());
        }
      } catch (_) {
        // checksum/counts পড়া না গেলেও ব্যাকআপ ফাইলটি ঠিক আছে;
        // রেকর্ডে checksum খালি থাকবে (যাচাই হয়নি দেখাবে)।
      }
      final record = BackupRecord(
        id: newId(),
        fileName: file.path.split('/').last,
        createdAt: DateTime.now(),
        sizeBytes: size,
        recordCount: count,
        formatVersion: BackupService.backupFormatVersion,
        checksum: checksum,
      );
      await p.saveBackupRecord(record);
      if (mounted) {
        setState(() => _statuses[record.id] =
            checksum.isEmpty
                ? _ChecksumStatus.noChecksum
                : _ChecksumStatus.verified);
      }
      _toast('JSON ব্যাকআপ তৈরি হয়েছে: ${record.fileName}');
    });
  }

  Future<void> _createDatabaseCopy(TrackerProvider p) async {
    return _run(() async {
      // .db কপি করার আগে ডাটাবেজ checkpoint করে বন্ধ করা
      // হয়, নইলে কপিতে শেষের লেখাগুলো বাদ পড়তে পারে।
      // কপি শেষে (ব্যর্থ হলেও) ডাটাবেজ আবার খোলা হয়।
      await AppDatabase.instance.checkpointAndClose();
      File file;
      try {
        file = await BackupService.createDatabaseCopy();
      } finally {
        await AppDatabase.instance.reopen();
      }
      final size = await file.length();
      final bytes = await file.readAsBytes();
      final record = BackupRecord(
        id: newId(),
        fileName: file.path.split('/').last,
        createdAt: DateTime.now(),
        sizeBytes: size,
        recordCount: p.totalRecordCount,
        formatVersion: BackupService.backupFormatVersion,
        checksum: sha256.convert(bytes).toString(),
      );
      await p.saveBackupRecord(record);
      if (mounted) {
        setState(
            () => _statuses[record.id] = _ChecksumStatus.verified);
      }
      _toast('ডাটাবেজ কপি তৈরি হয়েছে: ${record.fileName}');
    });
  }

  /// ব্যাকআপ রেকর্ড মোছা — রেকর্ডের সঙ্গে ফোনের backups
  /// ফোল্ডারে থাকা আসল ফাইলটিও মোছা হয় (v1.4.0+5-এ শুধু
  /// রেকর্ড মুছত, ফাইল থেকে যেত)। ফাইলের পথ রেকর্ড তৈরির
  /// সময়ের মতোই বের করা হয়: BackupService.backupDir() +
  /// fileName (checksum যাচাই _verifyOne-এ একই পথ ব্যবহার করে)।
  /// ফাইল আগেই না থাকলে রেকর্ড মোছা তবুও সফল হয়।
  Future<void> _deleteRecord(
      TrackerProvider p, BackupRecord r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ব্যাকআপ রেকর্ড মুছে ফেলবেন?'),
        content: Text(
          '“${r.fileName}” রেকর্ডটি তালিকা থেকে মুছে যাবে, আর '
          'ফোনের backups ফোল্ডারে থাকা ফাইলটিও মুছে যাবে।\n'
          'এই ব্যাকআপ দিয়ে পরে আর রিস্টোর করা যাবে না।',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('মুছে ফেলুন')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() async {
      // আগে ফাইল মোছা হয়; ফাইল না থাকলে বা মোছা না গেলেও
      // রেকর্ড মোছা হয় — তবে কী হয়েছে তা টোস্টে জানানো হয়।
      var fileDeleted = false;
      var fileWasMissing = false;
      String? fileError;
      try {
        final dir = await BackupService.backupDir();
        final file = File('${dir.path}/${r.fileName}');
        if (await file.exists()) {
          await file.delete();
          fileDeleted = true;
        } else {
          fileWasMissing = true;
        }
      } catch (e) {
        fileError = '$e';
      }
      // provider-এ রেকর্ড মোছার মেথড নেই — ডাটাবেজ থেকে
      // সরাসরি মোছা হয়, আর মেমরির তালিকা থেকেও সরানো হয়।
      await AppDatabase.instance.deleteBackupRecord(r.id);
      p.backupRecords.removeWhere((e) => e.id == r.id);
      if (mounted) {
        setState(() => _statuses.remove(r.id));
      }
      if (fileDeleted) {
        _toast('ব্যাকআপ রেকর্ড ও ফাইল — দুটোই মুছে ফেলা হয়েছে');
      } else if (fileWasMissing) {
        _toast('ফাইলটি আগেই ছিল না — শুধু রেকর্ডটি মুছে ফেলা হয়েছে');
      } else {
        _toast('রেকর্ড মুছে ফেলা হয়েছে, কিন্তু ফাইলটি মোছা যায়নি: '
            '$fileError');
      }
    });
  }

  Future<void> _restoreFromJson(TrackerProvider p) async {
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
        .fold<int>(0, (s, v) => s + v.length);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ব্যাকআপ থেকে রিস্টোর করবেন?'),
        content: Text(
          'এই ব্যাকআপে মোট $total টি রেকর্ড আছে। রিস্টোর করলে '
          'বর্তমান সব ডেটা মুছে ব্যাকআপের ডেটা বসবে।\n\n'
          'পরামর্শ: আগে নিজের বর্তমান ডেটার একটি ব্যাকআপ নিয়ে নিন।',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('রিস্টোর করুন')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() async {
      await p.restoreFromBackup(json!);
      // রিস্টোরে users টেবিলও বদলে যায় — LockProvider-এর
      // ব্যবহারকারী তালিকা আবার পড়া হয়, যাতে লক স্ক্রিন ও
      // ভূমিকার গেটগুলো নতুন তালিকা দেখায়। (নোট: রিস্টোর
      // করা ব্যবহারকারীদের PIN থাকলে অ্যাপ আবার লক হয় —
      // নতুন তালিকা দিয়েই আনলক করতে হবে।)
      if (mounted) await context.read<LockProvider>().load();
      _toast('রিস্টোর সম্পন্ন হয়েছে — সব ডেটা ব্যাকআপ থেকে এসেছে');
    });
  }

  Widget _checksumChip(_ChecksumStatus s) {
    final (label, color, icon) = switch (s) {
      _ChecksumStatus.verified => (
          'checksum ঠিক আছে',
          AppColors.success,
          Icons.verified_outlined
        ),
      _ChecksumStatus.mismatch => (
          'checksum মিলছে না — ফাইল নষ্ট/বদলে গেছে',
          AppColors.danger,
          Icons.warning_amber_outlined
        ),
      _ChecksumStatus.fileMissing => (
          'ফাইল পাওয়া যায়নি (শুধু রেকর্ড আছে)',
          AppColors.warning,
          Icons.folder_off_outlined
        ),
      _ChecksumStatus.noChecksum => (
          'checksum যাচাই হয়নি',
          AppColors.textSecondary,
          Icons.help_outline
        ),
      _ChecksumStatus.unknown => (
          'যাচাই হচ্ছে…',
          AppColors.textSecondary,
          Icons.hourglass_empty
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label,
                style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 11)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final records = p.backupRecords;

    return Scaffold(
      appBar: AppBar(title: const Text('ব্যাকআপ ব্যবস্থাপনা')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: AppColors.primarySoft,
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'এখানে অ্যাপে তৈরি ব্যাকআপগুলোর তালিকা থাকে। '
                'JSON ব্যাকআপ দিয়ে রিস্টোর করা যায়। .db কপি '
                'শুধু অতিরিক্ত সুরক্ষার কপি — .db ফাইল থেকে '
                'সরাসরি রিস্টোর করার পথ এই অ্যাপে নেই।',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed:
                      _busy ? null : () => _createJsonBackup(p),
                  icon: const Icon(Icons.backup_outlined),
                  label: const Text('JSON ব্যাকআপ নিন'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed:
                      _busy ? null : () => _createDatabaseCopy(p),
                  icon: const Icon(Icons.storage_outlined),
                  label: const Text('.db কপি নিন'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _restoreFromJson(p),
              icon: const Icon(Icons.restore_outlined),
              label: const Text('JSON ব্যাকআপ থেকে রিস্টোর করুন'),
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 16),
          Text('ব্যাকআপের তালিকা (${records.length} টি)',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (records.isEmpty)
            const SizedBox(
              height: 260,
              child: EmptyState(
                title: 'এখনো কোনো ব্যাকআপ রেকর্ড নেই',
                subtitle: 'উপরের বোতাম দিয়ে ব্যাকআপ নিলে সেটি '
                    'এই তালিকায় আসবে।',
                icon: Icons.backup_outlined,
              ),
            )
          else
            ...records.map((r) {
              final status =
                  _statuses[r.id] ?? _ChecksumStatus.unknown;
              final isDb =
                  r.fileName.toLowerCase().endsWith('.db');
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isDb
                                ? Icons.storage_outlined
                                : Icons.description_outlined,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(r.fileName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ),
                          IconButton(
                            tooltip: 'রেকর্ড মুছুন',
                            icon: const Icon(Icons.delete_outline,
                                color: AppColors.danger),
                            onPressed: _busy
                                ? null
                                : () => _deleteRecord(p, r),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${Fmt.date(r.createdAt)} • ${_timeLabel(r.createdAt)}'
                        ' • ${_sizeLabel(r.sizeBytes)}'
                        ' • ${r.recordCount} টি রেকর্ড'
                        ' • সংস্করণ v${r.formatVersion}',
                        style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      _checksumChip(status),
                      if (status == _ChecksumStatus.mismatch) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'এই ব্যাকআপ দিয়ে রিস্টোর করবেন না — '
                          'ফাইলটি নষ্ট বা বদলে গেছে।',
                          style: TextStyle(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                              fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
