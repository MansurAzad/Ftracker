import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'data/notifications/reminder_service.dart';
import 'data/providers/lock_provider.dart';
import 'data/providers/tracker_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PIN অবস্থা প্রথম ফ্রেমের আগেই পড়ে নেওয়া হয়, যাতে PIN সেট
  // থাকলে অ্যাপ খুলেই লক স্ক্রিন দেখায় — ট্যাব এক ঝলকও দেখা যায় না।
  // LockProvider-এর কনস্ট্রাক্টরও load() ডাকে; এখানে await করা
  // বাড়তি নিশ্চয়তা, load() idempotent বলে দুবার ডাকলে ক্ষতি নেই।
  final lockProvider = LockProvider();
  await lockProvider.load();
  final trackerProvider = TrackerProvider();
  // রিমাইন্ডার (স্থানীয় নোটিফিকেশন) চালুর আগেই তৈরি করা
  // হয় — ব্যর্থ হলে অ্যাপ আটকাবে না, শুধু নোটিফিকেশন বন্ধ
  // থাকবে।
  try {
    await ReminderService.init();
  } catch (_) {
    // নোটিফিকেশন ছাড়াই অ্যাপ চলবে।
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<LockProvider>.value(value: lockProvider),
        ChangeNotifierProvider<TrackerProvider>.value(
            value: trackerProvider),
      ],
      child: const FirozaApp(),
    ),
  );
  // ডাটাবেজ থেকে ডেটা লোড হতে একটু সময় লাগে, তাই চালুর
  // কয়েক সেকেন্ড পরে বকেয়া সেটেলমেন্ট / ব্যাকআপ / টার্গেট
  // যাচাই করে প্রয়োজন হলে নোটিফিকেশন দেখানো হয়।
  // best-effort: কোনো ভুল হলে চুপচাপ এড়িয়ে যাওয়া হয়।
  Future.delayed(const Duration(seconds: 5), () async {
    try {
      await ReminderService.checkAllAndNotify(trackerProvider);
    } catch (_) {}
  });
}
