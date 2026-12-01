import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/providers/tracker_provider.dart';
import 'features/brands/brands_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/installments/installments_screen.dart';
import 'features/more/more_screen.dart';
import 'features/targets/targets_screen.dart';

/// অ্যাপের কাঠামো — নিচে মাত্র ৫টি পরিষ্কার ট্যাব:
/// ড্যাশবোর্ড, ব্র্যান্ড, টার্গেট, কিস্তি, আরও।
/// ইনসেনটিভ, ক্লেইম, রিপোর্ট, পার্টনার ও ব্যাকআপ "আরও" ট্যাবে।
class FirozaApp extends StatefulWidget {
  const FirozaApp({super.key});

  @override
  State<FirozaApp> createState() => _S();
}

class _S extends State<FirozaApp> {
  int idx = 0;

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
    return MaterialApp(
      title: 'Firoza Incentive Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: loading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('ডেটা লোড হচ্ছে…',
                        style:
                            TextStyle(color: AppColors.textSecondary)),
                  ],
                ),
              )
            : IndexedStack(index: idx, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: idx,
          onDestinationSelected: (i) => setState(() => idx = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard_rounded),
                label: 'ড্যাশবোর্ড'),
            NavigationDestination(
                icon: Icon(Icons.smartphone_outlined),
                selectedIcon: Icon(Icons.smartphone_rounded),
                label: 'ব্র্যান্ড'),
            NavigationDestination(
                icon: Icon(Icons.flag_outlined),
                selectedIcon: Icon(Icons.flag_rounded),
                label: 'টার্গেট'),
            NavigationDestination(
                icon: Icon(Icons.credit_card_outlined),
                selectedIcon: Icon(Icons.credit_card_rounded),
                label: 'কিস্তি'),
            NavigationDestination(
                icon: Icon(Icons.more_horiz_outlined),
                selectedIcon: Icon(Icons.more_horiz_rounded),
                label: 'আরও'),
          ],
        ),
      ),
    );
  }
}
