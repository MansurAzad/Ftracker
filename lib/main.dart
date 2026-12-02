import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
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
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<LockProvider>.value(value: lockProvider),
        ChangeNotifierProvider(create: (_) => TrackerProvider()),
      ],
      child: const FirozaApp(),
    ),
  );
}
