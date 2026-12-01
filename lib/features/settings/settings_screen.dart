import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/backup/backup_service.dart';
import '../../data/providers/tracker_provider.dart';

/// ডেটা ও ব্যাকআপ — সব ডেটা একটিমাত্র ডাটাবেজে থাকে।
/// এখান থেকে এক ট্যাপে পুরো ডেটার ব্যাকআপ ফাইল তৈরি করে
/// ডাউনলোড/শেয়ার করা যায়, আর ব্যাকআপ থেকে রিস্টোরও করা যায়।
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  DateTime? _lastBackupAt;

  @override
  void initState() {
    super.initState();
    _loadLastBackup();
  }

  Future<void> _loadLastBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString('last_backup_at');
    if (v != null && mounted) {
      setState(() => _lastBackupAt = DateTime.tryParse(v));
    }
  }

  Future<void> _markBackupDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'last_backup_at', DateTime.now().toIso8601String());
    if (mounted) setState(() => _lastBackupAt = DateTime.now());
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

  Future<void> _backupJson() => _run(() async {
        final file = await BackupService.createJsonBackup(
            TrackerProvider.appVersion);
        await _markBackupDone();
        await BackupService.shareFile(file,
            text: 'Firoza Enterprise — সম্পূর্ণ ডেটা ব্যাকআপ '
                '(এই ফাইল দিয়ে রিস্টোর করা যাবে)');
        _toast('ব্যাকআপ তৈরি হয়েছে: ${file.path.split('/').last}');
      });

  Future<void> _backupDatabase() => _run(() async {
        final File file = await BackupService.createDatabaseCopy();
        await _markBackupDone();
        await BackupService.shareFile(file,
            text: 'Firoza Enterprise — ডাটাবেজ ফাইলের কপি');
        _toast('ডাটাবেজ কপি তৈরি হয়েছে');
      });

  Future<void> _exportCsv(TrackerProvider p) => _run(() async {
        final file = await BackupService.createCsvFile(
            'firoza_installments', p.installmentCsv());
        await BackupService.shareFile(file,
            text: 'কিস্তি বিক্রির হিসাব (CSV)');
      });

  Future<void> _restore() async {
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
    final counts = data.map((k, v) => MapEntry(k, (v as List).length));
    final total = counts.values.fold(0, (a, b) => a + b);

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
    final p = context.read<TrackerProvider>();
    await _run(() async {
      await p.restoreFromBackup(json!);
      _toast('রিস্টোর সম্পন্ন হয়েছে — সব ডেটা ব্যাকআপ থেকে এসেছে');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ডেটা ও ব্যাকআপ')),
      body: ListView(
        padding: AppSpacing.page,
        children: [
          // --- ডাটাবেজের অবস্থা ---
          Card(
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.storage_rounded,
                          color: AppColors.primaryDark),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('একটিমাত্র ডাটাবেজ',
                              style: theme.textTheme.titleMedium),
                          Text(
                            p.databaseAvailable
                                ? 'সব ডেটা firoza_tracker.db ফাইলে সেভ থাকে — '
                                    'অ্যাপ বন্ধ করলেও ডেটা থেকে যায়।'
                                : 'ডাটাবেজ এখন পাওয়া যাচ্ছে না — ডেটা আপাতত '
                                    'মেমরিতে আছে।',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  const Divider(),
                  _row('টার্গেট (ব্র্যান্ড)', '${p.targets.length} টি'),
                  _row('ইনসেনটিভ নিয়ম', '${p.incentives.length} টি'),
                  _row('ক্লেইম', '${p.claims.length} টি'),
                  _row('কিস্তি বিক্রি', '${p.installmentSales.length} টি'),
                  _row('ব্যাংক রিসিট', '${p.receiptCount} টি'),
                  const Divider(),
                  _row('মোট রেকর্ড', '${p.totalRecordCount} টি',
                      bold: true),
                  if (_lastBackupAt != null) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      const Icon(Icons.verified_outlined,
                          size: 16, color: AppColors.success),
                      const SizedBox(width: 6),
                      Text('সর্বশেষ ব্যাকআপ: ${Fmt.date(_lastBackupAt!)}',
                          style: const TextStyle(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('ব্যাকআপ', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'এক ট্যাপে পুরো ডেটার ব্যাকআপ ফাইল তৈরি হবে — তারপর '
            'শেয়ার শিট থেকে ফোনে ডাউনলোড, Google Drive, WhatsApp '
            'বা ইমেইলে পাঠিয়ে রাখতে পারবেন।',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _backupJson,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.backup_outlined),
            label: const Text('এখনই ব্যাকআপ নিন (সব ডেটা)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _backupDatabase,
            icon: const Icon(Icons.file_download_outlined),
            label: const Text('ডাটাবেজ ফাইল (.db) ডাউনলোড'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _exportCsv(p),
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('কিস্তি হিসাব CSV ডাউনলোড'),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: p.installmentCsv()));
              _toast('CSV কপি হয়েছে — Excel/Sheets-এ পেস্ট করুন');
            },
            icon: const Icon(Icons.copy_outlined, size: 18),
            label: const Text('কিস্তি CSV কপি করুন'),
          ),
          const SizedBox(height: 16),
          Text('রিস্টোর', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'আগের নেওয়া ব্যাকআপ (.json) ফাইল বেছে নিলে সব ডেটা '
            'সেখান থেকে ফিরে আসবে। রিস্টোরে বর্তমান ডেটা বদলে '
            'যাবে — তাই নিশ্চিত হয়ে করুন।',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.restore_outlined),
            label: const Text('ব্যাকআপ থেকে রিস্টোর করুন'),
          ),
          const SizedBox(height: 24),
          Card(
            color: AppColors.infoSoft,
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('মনে রাখবেন',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  const Text(
                    '• সপ্তাহে অন্তত একবার ব্যাকআপ নিয়ে ফোনের বাইরে '
                    '(Drive/ইমেইল) রেখে দিন — ফোন হারালেও ডেটা থাকবে।\n'
                    '• ক্রেতার কাছ থেকে কিস্তি আদায় ফাইন্যান্স '
                    'কোম্পানির দায়িত্ব — এই অ্যাপ শুধু দোকানের '
                    'প্রাপ্তি (ডাউন পেমেন্ট + কোম্পানির ব্যাংক জমা) রাখে।\n'
                    '• অ্যাপ সংস্করণ: 1.2.0',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.textSecondary)),
            Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      );
}
