import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/l10n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'data/providers/app_preferences_provider.dart';
import 'data/providers/lock_provider.dart';
import 'data/providers/tracker_provider.dart';
import 'features/brands/brands_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/installments/installments_screen.dart';
import 'features/lock/lock_screen.dart';
import 'features/more/more_screen.dart';
import 'features/targets/targets_screen.dart';

/// অ্যাপের কাঠামো — নিচে মাত্র ৫টি পরিষ্কার ট্যাব:
/// ড্যাশবোর্ড, ব্র্যান্ড, টার্গেট, কিস্তি, আরও।
/// ইনসেনটিভ, ক্লেইম, রিপোর্ট, পার্টনার ও ব্যাকআপ "আরও" ট্যাবে।
///
/// PIN লক: PIN সেট থাকলে আর আনলক না হলে ট্যাবের বদলে লক স্ক্রিন
/// দেখায় (নিচের নেভিগেশন বারসহ লুকিয়ে থাকে)। PIN সেট না থাকলে
/// বা আনলক হয়ে গেলে আগের মতোই ৫টি ট্যাব চলে।
///
/// অটো-লক: অ্যাপ ব্যাকগ্রাউন্ডে গিয়ে ৫ মিনিট (LockProvider.
/// autoLockTimeout) থাকলে ফিরে এসে আবার পিন লাগবে — অ্যাপ
/// খোলা অবস্থায় ট্যাব বদলালে বা অল্প সময়ের জন্য অন্য অ্যাপে
/// গেলে লক হয় না।
class FirozaApp extends StatefulWidget {
  const FirozaApp({super.key});

  @override
  State<FirozaApp> createState() => _S();
}

class _S extends State<FirozaApp> with WidgetsBindingObserver {
  int idx = 0;

  /// অ্যাপ কখন ব্যাকগ্রাউন্ডে গেল (null = এখন ফোরগ্রাউন্ডে)।
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final at = _backgroundedAt;
      _backgroundedAt = null;
      // ৫ মিনিট বা তার বেশি ব্যাকগ্রাউন্ডে থাকলে ফিরে এসে
      // আবার পিন লাগবে। lock() PIN সেট না থাকলে কিছু করে না।
      if (at != null &&
          mounted &&
          DateTime.now().difference(at) >=
              LockProvider.autoLockTimeout) {
        context.read<LockProvider>().lock();
      }
    }
  }

  final pages = const [
    DashboardScreen(),
    BrandsScreen(),
    TargetsScreen(),
    InstallmentsScreen(),
    MoreScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final loading = context.watch<TrackerProvider>().isLoading;
    final lock = context.watch<LockProvider>();
    // ভাষা/থিমের পছন্দ বদলালে এই watch-এর কারণে MaterialApp
    // আবার আঁকা হয় — ট্যাবের লেবেল আর থিম সঙ্গে সঙ্গে বদলায়।
    final prefs = context.watch<AppPreferencesProvider>();
    final lang = prefs.languageCode;
    // লোডিং লেখার রঙ: এই build-এর context MaterialApp-এর
    // উপরে, তাই Theme.of(context) এখানে অ্যাপের থিম দেবে না —
    // থিম মোড + ফোনের brightness দেখে হাতে রঙ বাছা হয়।
    final isDark = prefs.themeMode == ThemeMode.dark ||
        (prefs.themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final loadingTextColor =
        isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
    // PIN অবস্থা এখনো পড়া হয়নি বা ডেটা লোড হচ্ছে — স্পিনার।
    // PIN সেট থাকলে আর আনলক না হলে লক স্ক্রিন; নইলে ৫টি ট্যাব।
    final locked = lock.loaded && lock.pinSet && !lock.unlocked;
    // অডিট লগে actor: বর্তমান ব্যবহারকারীর নাম — ব্যবহারকারী
    // বদলালে বা আনলক করলে LockProvider notify করে, আর এই
    // build আবার চলে বলে নামটি সঙ্গে সঙ্গে হালনাগাদ হয়।
    // শুধু একটি String ফিল্ড বসানো হয় — notify হয় না, তাই
    // rebuild লুপ হয় না।
    final tracker = context.read<TrackerProvider>();
    final actorName = lock.currentUser?.name;
    if (actorName != null && tracker.currentActor != actorName) {
      tracker.currentActor = actorName;
    }
    return MaterialApp(
      title: 'Firoza Incentive Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: prefs.themeMode,
      home: Scaffold(
        body: loading || !lock.loaded
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(AppStrings.t('loading_data', lang),
                        style: TextStyle(color: loadingTextColor)),
                  ],
                ),
              )
            : locked
                ? const LockScreen(mode: LockMode.unlock)
                : IndexedStack(index: idx, children: pages),
        bottomNavigationBar: locked
            ? null
            : NavigationBar(
                selectedIndex: idx,
                onDestinationSelected: (i) => setState(() => idx = i),
                destinations: [
                  NavigationDestination(
                      icon: const Icon(Icons.dashboard_outlined),
                      selectedIcon: const Icon(Icons.dashboard_rounded),
                      label: AppStrings.t('tab_dashboard', lang)),
                  NavigationDestination(
                      icon: const Icon(Icons.smartphone_outlined),
                      selectedIcon: const Icon(Icons.smartphone_rounded),
                      label: AppStrings.t('tab_brands', lang)),
                  NavigationDestination(
                      icon: const Icon(Icons.flag_outlined),
                      selectedIcon: const Icon(Icons.flag_rounded),
                      label: AppStrings.t('tab_targets', lang)),
                  NavigationDestination(
                      icon: const Icon(Icons.credit_card_outlined),
                      selectedIcon: const Icon(Icons.credit_card_rounded),
                      label: AppStrings.t('tab_installments', lang)),
                  NavigationDestination(
                      icon: const Icon(Icons.more_horiz_outlined),
                      selectedIcon: const Icon(Icons.more_horiz_rounded),
                      label: AppStrings.t('tab_more', lang)),
                ],
              ),
      ),
    );
  }
}
