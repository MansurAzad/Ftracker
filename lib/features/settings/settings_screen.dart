import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/backup/backup_service.dart';
import '../../data/database/app_database.dart';
import '../../data/notifications/reminder_service.dart';
import '../../data/providers/app_preferences_provider.dart';
import '../../data/providers/lock_provider.dart';
import '../../data/providers/tracker_provider.dart';
import '../../features/lock/lock_screen.dart';
import '../../widgets/database_unavailable_banner.dart';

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
  bool _notifyOverdue = true;
  bool _notifyBackup = true;
  bool _notifyTargetDeadline = true;

  @override
  void initState() {
    super.initState();
    _loadLastBackup();
    _loadNotificationPrefs();
  }

  /// রিমাইন্ডার টগলের অবস্থা পড়ে — ডিফল্ট চালু।
  Future<void> _loadNotificationPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _notifyOverdue =
          prefs.getBool(ReminderService.keyOverdueAlerts) ?? true;
      _notifyBackup =
          prefs.getBool(ReminderService.keyBackupReminder) ?? true;
      _notifyTargetDeadline = prefs.getBool(
              ReminderService.keyTargetDeadlineReminder) ??
          true;
    });
  }

  Future<void> _setNotificationPref(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (!mounted) return;
    setState(() {
      if (key == ReminderService.keyOverdueAlerts) {
        _notifyOverdue = value;
      } else if (key == ReminderService.keyBackupReminder) {
        _notifyBackup = value;
      } else if (key == ReminderService.keyTargetDeadlineReminder) {
        _notifyTargetDeadline = value;
      }
    });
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

  /// ব্যাকআপ/CSV শেয়ার করার আগের সতর্কতা — এই ফাইলে গ্রাহকের
  /// নাম ও ফোন নম্বর প্লেইনটেক্সটে থাকে, WhatsApp/Drive/ইমেইলে
  /// পাঠালে সেটি আর শুধু দোকানের হাতে থাকে না। শেয়ারের তিনটি
  /// কাজের (JSON ব্যাকআপ, .db কপি, CSV) আগেই এটি দেখানো হয়।
  /// true ফিরলে তবেই শেয়ার করা যাবে।
  Future<bool> _confirmPlaintextShare() async {
    final lang =
        context.read<AppPreferencesProvider>().languageCode;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('শেয়ার করার আগে নিশ্চিত হোন'),
        content: const Text(
          'এই ফাইলে গ্রাহকের নাম ও ফোন নম্বর আছে। '
          'WhatsApp/Drive-এ পাঠানোর আগে নিশ্চিত হোন।',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppStrings.t('common_cancel', lang))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(AppStrings.t('common_share', lang))),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _backupJson() async {
    if (!await _confirmPlaintextShare()) return;
    return _run(() async {
        final file = await BackupService.createJsonBackup(
            TrackerProvider.appVersion);
        await _markBackupDone();
        await BackupService.shareFile(file,
            text: 'Firoza Enterprise — সম্পূর্ণ ডেটা ব্যাকআপ '
                '(এই ফাইল দিয়ে রিস্টোর করা যাবে)');
        _toast('ব্যাকআপ তৈরি হয়েছে: ${file.path.split('/').last}');
      });
  }

  Future<void> _backupDatabase() async {
    if (!await _confirmPlaintextShare()) return;
    return _run(() async {
        // .db কপি করার আগে ডাটাবেজ checkpoint করে বন্ধ করা
        // হয়, নইলে কপিতে শেষের লেখাগুলো বাদ পড়তে পারে।
        // কপি শেষে ডাটাবেজ আবার খোলা হয়।
        await AppDatabase.instance.checkpointAndClose();
        final File file = await BackupService.createDatabaseCopy();
        await AppDatabase.instance.reopen();
        await _markBackupDone();
        await BackupService.shareFile(file,
            text: 'Firoza Enterprise — ডাটাবেজ ফাইলের কপি');
        _toast('ডাটাবেজ কপি তৈরি হয়েছে');
      });
  }

  Future<void> _exportCsv(TrackerProvider p) async {
    if (!await _confirmPlaintextShare()) return;
    return _run(() async {
        final file = await BackupService.createCsvFile(
            'firoza_installments', p.installmentCsv());
        await BackupService.shareFile(file,
            text: 'কিস্তি বিক্রির হিসাব (CSV)');
      });
  }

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
              child: Text(AppStrings.t(
                  'common_cancel',
                  context
                      .read<AppPreferencesProvider>()
                      .languageCode))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(AppStrings.t(
                  'common_restore',
                  context
                      .read<AppPreferencesProvider>()
                      .languageCode))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final p = context.read<TrackerProvider>();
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

  // ---- PIN লক (নিরাপত্তা) ----
  // প্রবাহ:
  // - সেট: LockScreen(setup) → দুই ধাপে নতুন পিন → setPin।
  // - পরিবর্তন: ১) LockScreen(verify) দিয়ে বর্তমান পিন যাচাই
  //   (সফল হলে যাচাই হওয়া PIN স্ট্রিং ফেরত আসে), ২) LockScreen
  //   (change) দিয়ে নতুন পিন → setPin।
  // - সরানো: ১) LockScreen(verify) দিয়ে বর্তমান পিন যাচাই,
  //   ২) নিশ্চিতকরণ ডায়ালগ, ৩) removePin(যাচাই হওয়া PIN)।
  Future<void> _setPin() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => const LockScreen(mode: LockMode.setup)),
    );
    if (ok == true && mounted) {
      _toast('PIN সেট হয়েছে — এখন থেকে অ্যাপ খুলতে পিন লাগবে');
    }
  }

  /// বর্তমান PIN যাচাই করে যাচাই হওয়া PIN স্ট্রিং ফেরত দেয়;
  /// বাতিল/ভুল হলে null।
  Future<String?> _verifyCurrentPin() async {
    final pin = await Navigator.push<String>(
      context,
      MaterialPageRoute(
          builder: (_) => const LockScreen(mode: LockMode.verify)),
    );
    return pin;
  }

  Future<void> _changePin() async {
    final currentPin = await _verifyCurrentPin();
    if (currentPin == null || !mounted) return;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => const LockScreen(mode: LockMode.change)),
    );
    if (ok == true && mounted) _toast('PIN পরিবর্তন হয়েছে');
  }

  Future<void> _removePin() async {
    final currentPin = await _verifyCurrentPin();
    if (currentPin == null || !mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN সরিয়ে ফেলবেন?'),
        content: const Text(
            'এরপর অ্যাপ খুলতে আর পিন লাগবে না — ফোন হাতে পেলেই '
            'যে কেউ অ্যাপের ডেটা দেখতে পারবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppStrings.t(
                  'common_cancel',
                  context
                      .read<AppPreferencesProvider>()
                      .languageCode))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(AppStrings.t(
                  'common_remove_pin',
                  context
                      .read<AppPreferencesProvider>()
                      .languageCode))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final removed =
        await context.read<LockProvider>().removePin(currentPin);
    if (mounted) {
      _toast(removed ? 'PIN সরানো হয়েছে' : 'PIN সরানো যায়নি');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final lock = context.watch<LockProvider>();
    final prefs = context.watch<AppPreferencesProvider>();
    final lang = prefs.languageCode;
    final theme = Theme.of(context);
    // ডার্ক মোডে এই স্ক্রিনের হার্ডকোড করা হালকা রঙ (primarySoft,
    // infoSoft, textSecondary, success) পড়া যেত না — তাই এখানে
    // brightness দেখে গাঢ় ছায়া বাছা হয়। অন্য স্ক্রিনগুলো এখনো
    // AppColors-এর হালকা রঙ সরাসরি ব্যবহার করে (সীমা — দেখুন
    // app_theme.dart-এর AppTheme.dark ডক)।
    final isDark = theme.brightness == Brightness.dark;
    final softBg =
        isDark ? AppColors.darkPrimarySoft : AppColors.primarySoft;
    final softIcon =
        isDark ? AppColors.darkPrimaryDark : AppColors.primaryDark;
    final infoBg = isDark ? AppColors.darkInfoSoft : AppColors.infoSoft;
    final successColor =
        isDark ? AppColors.darkSuccess : AppColors.success;
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('settings_title', lang))),
      body: ListView(
        padding: AppSpacing.page,
        children: [
          // --- চেহারা ও ভাষা ---
          Text(AppStrings.t('settings_appearance', lang),
              style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            AppStrings.t('settings_appearance_sub', lang),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(AppStrings.t('settings_language', lang),
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              ButtonSegment<String>(
                value: 'bn',
                label:
                    Text(AppStrings.t('settings_language_bn', lang)),
              ),
              ButtonSegment<String>(
                value: 'en',
                label:
                    Text(AppStrings.t('settings_language_en', lang)),
              ),
            ],
            selected: {lang},
            onSelectionChanged: (selected) =>
                prefs.setLanguage(selected.first),
          ),
          const SizedBox(height: 16),
          Text(AppStrings.t('settings_theme', lang),
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          // তিনটি মান (system/light/dark) — বাইনারি সুইচে
          // 'system' প্রকাশ করা যায় না বলেই SegmentedButton।
          SegmentedButton<String>(
            segments: [
              ButtonSegment<String>(
                value: 'system',
                label:
                    Text(AppStrings.t('settings_theme_system', lang)),
                icon: const Icon(Icons.brightness_auto_outlined,
                    size: 18),
              ),
              ButtonSegment<String>(
                value: 'light',
                label:
                    Text(AppStrings.t('settings_theme_light', lang)),
                icon: const Icon(Icons.light_mode_outlined, size: 18),
              ),
              ButtonSegment<String>(
                value: 'dark',
                label: Text(AppStrings.t('settings_theme_dark', lang)),
                icon: const Icon(Icons.dark_mode_outlined, size: 18),
              ),
            ],
            selected: {prefs.themeModeCode},
            onSelectionChanged: (selected) =>
                prefs.setThemeModeCode(selected.first),
          ),
          const SizedBox(height: 16),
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
                        color: softBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.storage_rounded,
                          color: softIcon),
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
                      Icon(Icons.verified_outlined,
                          size: 16, color: successColor),
                      const SizedBox(width: 6),
                      Text('সর্বশেষ ব্যাকআপ: ${Fmt.date(_lastBackupAt!)}',
                          style: TextStyle(
                              color: successColor,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // ডাটাবেজ খোলা যায়নি — এখন যা লিখবেন তা অ্যাপ বন্ধ
          // করলে মুছে যাবে (মেমরিতে চলছে)।
          DatabaseUnavailableBanner(visible: !p.databaseAvailable),
          if (!p.databaseAvailable) const SizedBox(height: 8),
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
            onPressed: () async {
              // CSV-তেও গ্রাহকের নাম ও ফোন প্লেইনটেক্সটে থাকে —
              // তাই অন্য শেয়ার কাজগুলোর মতোই আগে সতর্কবার্তা।
              if (!await _confirmPlaintextShare()) return;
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
          const SizedBox(height: 16),
          Text('নিরাপত্তা (PIN লক)', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            lock.pinSet
                ? 'অ্যাপ খুলতে ৪ সংখ্যার পিন লাগে। অ্যাপ ৫ মিনিট '
                    'ব্যাকগ্রাউন্ডে থাকলে ফিরে এসে আবার পিন লাগবে। '
                    'PIN ভুলে গেলে তা ফেরত পাওয়া যাবে না — শুধু '
                    'ব্যাকআপ থেকে ডেটা রিস্টোর করা যাবে।'
                : '৪ সংখ্যার পিন সেট করলে অ্যাপ খুলতে পিন লাগবে — '
                    'ফোন অন্যের হাতে গেলেও অ্যাপের ডেটা দেখা যাবে না।',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (!lock.pinSet)
            FilledButton.icon(
              onPressed: _busy ? null : _setPin,
              icon: const Icon(Icons.lock_outlined),
              label: const Text('PIN সেট করুন'),
            )
          else ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : _changePin,
              icon: const Icon(Icons.password_outlined),
              label: const Text('PIN পরিবর্তন করুন'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _removePin,
              icon: const Icon(Icons.lock_open_outlined),
              label: const Text('PIN সরান'),
            ),
          ],
          const SizedBox(height: 16),
          Text(AppStrings.t('settings_reminders', lang),
              style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'অ্যাপ চালু হলে বকেয়া সেটেলমেন্ট আর ব্যাকআপের কথা '
            'মনে করিয়ে দেওয়া হয় — সব স্থানীয় নোটিফিকেশন, '
            'কোনো সার্ভার বা ইন্টারনেট লাগে না। ফোনের সেটিংসে '
            'নোটিফিকেশন বন্ধ থাকলে এগুলো দেখাবে না।',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                AppStrings.t('settings_reminder_overdue', lang)),
            subtitle: Text(AppStrings.t(
                'settings_reminder_overdue_sub', lang)),
            value: _notifyOverdue,
            onChanged: (v) => _setNotificationPref(
                ReminderService.keyOverdueAlerts, v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                AppStrings.t('settings_reminder_backup', lang)),
            subtitle: Text(AppStrings.t(
                'settings_reminder_backup_sub', lang)),
            value: _notifyBackup,
            onChanged: (v) => _setNotificationPref(
                ReminderService.keyBackupReminder, v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                AppStrings.t('settings_reminder_target', lang)),
            subtitle: Text(AppStrings.t(
                'settings_reminder_target_sub', lang)),
            value: _notifyTargetDeadline,
            onChanged: (v) => _setNotificationPref(
                ReminderService.keyTargetDeadlineReminder, v),
          ),
          const SizedBox(height: 16),
          Card(
            color: infoBg,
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
                style: TextStyle(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant)),
            Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      );
}
