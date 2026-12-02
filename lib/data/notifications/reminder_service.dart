import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/providers/tracker_provider.dart';

/// স্থানীয় (লোকাল) রিমাইন্ডার — কোনো সার্ভার নেই, কোনো
/// ইন্টারনেট লাগে না। অ্যাপ চালু হলে [checkAllAndNotify]
/// ডেকে বকেয়া সেটেলমেন্ট, ব্যাকআপ ও টার্গেটের সময়সীমা
/// যাচাই করে প্রয়োজন হলে এখনই নোটিফিকেশন দেখায়।
///
/// সীমা: `timezone` প্যাকেজ ডিপেন্ডেন্সি নেই বলে ভবিষ্যতের
/// নির্দিষ্ট সময়ে (zoned) শিডিউল করা হয় না — অ্যাপ চালু
/// হওয়ার সময় যাচাই করে তাৎক্ষণিক নোটিফিকেশন দেখানো হয়।
/// নোটিফিকেশন বন্ধ থাকলে বা অনুমতি না থাকলে কিছুই দেখাবে
/// না, অ্যাপও আটকাবে না — সব কল best-effort try/catch-এ
/// মোড়া।
class ReminderService {
  ReminderService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  /// Settings-এ ব্যবহৃত টগলের কী — একই কী এখানে পড়া হয়।
  static const String keyOverdueAlerts = 'notify_overdue';
  static const String keyBackupReminder = 'notify_backup';

  /// টার্গেটের সময়সীমার মনে করিয়ে দেওয়ার টগলের কী —
  /// Settings স্ক্রিনে এই কী-তেই লেখা হয়, এখানে পড়া হয়।
  /// ডিফল্ট চালু (কী না থাকলে [_enabled] true ধরে)।
  static const String keyTargetDeadlineReminder =
      'target_deadline_reminder';

  /// পুরোনো নাম — একই কী-র উপনাম, যাতে আগের কোড ভাঙে না।
  static const String keyTargetNudge = keyTargetDeadlineReminder;

  /// ব্যাকআপ কত দিন না নিলে মনে করিয়ে দেবে (ব্যবহারকারী
  /// বদলাতে চাইলে এখানকার সংখ্যাটাই বদলাতে হবে)।
  static const int backupDueAfterDays = 7;

  /// মাস শেষ হতে কত দিন বাকি থাকলে টার্গেটের কথা মনে
  /// করিয়ে দেবে।
  static const int targetNudgeWithinDays = 3;

  static const _androidDetails = AndroidNotificationDetails(
    'firoza_reminders',
    'ফিরোজা রিমাইন্ডার',
    channelDescription: 'বকেয়া সেটেলমেন্ট, ব্যাকআপ ও টার্গেটের মনে করিয়ে দেওয়া',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const _details = NotificationDetails(
    android: _androidDetails,
    iOS: DarwinNotificationDetails(),
  );

  /// অ্যাপ চালুর আগে একবার ডাকতে হয় — ব্যর্থ হলে throw
  /// করে না, শুধু নোটিফিকেশন বন্ধ থাকে।
  static Future<void> init() async {
    if (_initialized) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(android: android, iOS: ios);
      await _plugin.initialize(settings);
      // Android 13+ ও iOS-এ রানটাইমে অনুমতি চাওয়া হয়;
      // ব্যবহারকারী না দিলে শুধু নোটিফিকেশন আসবে না।
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
              DarwinFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  static Future<bool> _enabled(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> _show(int id, String title, String body) async {
    if (!_initialized) return;
    try {
      await _plugin.show(id, title, body, _details);
    } catch (_) {
      // নোটিফিকেশন দেখাতে না পারলে অ্যাপের কাজ আটকাবে না।
    }
  }

  /// মেয়াদোত্তীর্ণ (overdue) সেটেলমেন্ট থাকলে সতর্কবার্তা।
  static Future<void> checkOverdueAndNotify(
      TrackerProvider provider) async {
    try {
      if (!await _enabled(keyOverdueAlerts)) return;
      final overdue = provider.installmentSales
          .where((s) => s.isOverdue())
          .toList();
      if (overdue.isEmpty) return;
      final outstanding =
          overdue.fold(0.0, (sum, s) => sum + s.partnerOutstanding);
      final firstNames = overdue
          .take(2)
          .map((s) => s.customerName)
          .where((n) => n.isNotEmpty)
          .join(', ');
      await _show(
        1001,
        'সেটেলমেন্ট বকেয়া: ${overdue.length}টি বিক্রি',
        'পার্টনারের টাকা আসার সময় পেরিয়ে গেছে — মোট বাকি '
        '৳ ${outstanding.toStringAsFixed(0)}'
        '${firstNames.isNotEmpty ? ' ($firstNames)' : ''}। '
        'কিস্তি ট্যাবে গিয়ে দেখুন।',
      );
    } catch (_) {}
  }

  /// শেষ ব্যাকআপ ৭ দিনের বেশি আগে (বা কখনো নেওয়া হয়নি)
  /// হলে ব্যাকআপের মনে করিয়ে দেওয়া।
  static Future<void> checkBackupDueAndNotify() async {
    try {
      if (!await _enabled(keyBackupReminder)) return;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('last_backup_at');
      final last = raw == null ? null : DateTime.tryParse(raw);
      if (last != null &&
          DateTime.now().difference(last).inDays < backupDueAfterDays) {
        return;
      }
      await _show(
        1002,
        'ব্যাকআপ নেওয়ার সময় হয়েছে',
        last == null
            ? 'এখনো একবারও ব্যাকআপ নেওয়া হয়নি — ডেটা ও ব্যাকআপ '
                'পাতা থেকে এক ট্যাপে ব্যাকআপ নিয়ে রাখুন।'
            : 'শেষ ব্যাকআপ নেওয়া হয়েছে ${DateTime.now().difference(last).inDays} দিন আগে — '
                'ডেটা ও ব্যাকআপ পাতা থেকে আবার ব্যাকআপ নিয়ে রাখুন।',
      );
    } catch (_) {}
  }

  /// মাস শেষ হতে ৩ দিন বা কম বাকি থাকলে আর টার্গেট বাকি
  /// থাকলে টার্গেটের মনে করিয়ে দেওয়া।
  static Future<void> checkTargetDeadlineAndNotify(
      TrackerProvider provider) async {
    try {
      if (!await _enabled(keyTargetDeadlineReminder)) return;
      final now = DateTime.now();
      final lastDay = DateTime(now.year, now.month + 1, 0).day;
      final daysLeft = lastDay - now.day;
      if (daysLeft > targetNudgeWithinDays) return;
      final targets =
          provider.targetsForMonth(provider.selectedMonth);
      final pending =
          targets.where((t) => t.remainingQty > 0).toList();
      if (pending.isEmpty) return;
      final remaining =
          pending.fold(0, (sum, t) => sum + t.remainingQty);
      await _show(
        1003,
        'টার্গেটের সময়সীমা এগিয়ে আসছে',
        '${TrackerProvider.monthLabel(provider.selectedMonth)} মাসের '
        'টার্গেট শেষ হতে ${daysLeft == 0 ? 'আজই শেষ দিন' : '$daysLeft দিন বাকি'} — '
        'আরও $remaining পিস বাকি আছে।',
      );
    } catch (_) {}
  }

  /// অ্যাপ চালু হলে ডাকার জন্য একটাই এন্ট্রি পয়েন্ট —
  /// তিনটি যাচাই একসঙ্গে চালায়; কোনো একটা ব্যর্থ হলেও
  /// বাকিগুলো চলে।
  static Future<void> checkAllAndNotify(TrackerProvider provider) async {
    await checkOverdueAndNotify(provider);
    await checkBackupDueAndNotify();
    await checkTargetDeadlineAndNotify(provider);
  }
}
