import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/constants/brands.dart';
import '../../widgets/stat_card.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/brand_card.dart';
import '../settings/settings_screen.dart';
import '../brands/brand_detail_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'ডেটা ও ব্যাকআপ',
            icon: const Icon(Icons.backup_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Firoza Enterprise',
                style: TextStyle(fontWeight: FontWeight.w800)),
            Text('ইনসেনটিভ ও টার্গেট ট্র্যাকার',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- ডাটাবেজ ত্রুটির ব্যানার ----
          if (!p.databaseAvailable || p.lastDatabaseError != null)
            Card(
              color: const Color(0xFFFDECEA),
              child: ListTile(
                leading: const Icon(Icons.error_outline,
                    color: AppColors.danger),
                title: const Text('ডাটাবেজ খোলা যায়নি',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                  p.lastDatabaseError ??
                      'ডাটাবেজ খোলা যায়নি — ডেটা সেভ হবে না',
                ),
              ),
            ),
          if (!p.databaseAvailable || p.lastDatabaseError != null)
            const SizedBox(height: 12),
          // ---- মাস নির্বাচন ----
          Card(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'আগের মাস',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => p.selectMonth(
                        TrackerProvider.addMonths(month, -1)),
                  ),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: months.contains(month) ? month : null,
                        hint: Text(TrackerProvider.monthLabel(month)),
                        isExpanded: true,
                        items: months
                            .map((m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                    TrackerProvider.monthLabel(m),
                                    style: TextStyle(
                                      fontWeight: m == month
                                          ? FontWeight.w800
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ))
                            .toList(),
                        onChanged: (m) {
                          if (m != null) p.selectMonth(m);
                        },
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'পরের মাস',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => p.selectMonth(
                        TrackerProvider.addMonths(month, 1)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${TrackerProvider.monthLabel(month)}-এর হিসাব',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              StatCard(
                  title: 'মোট টার্গেট (পিস)',
                  value: Fmt.qty(p.totalTargetQty),
                  icon: Icons.flag_outlined,
                  color: AppColors.primary),
              StatCard(
                  title: 'মোট অর্জন (পিস)',
                  value: Fmt.qty(p.totalAchievedQty),
                  icon: Icons.check_circle_outline,
                  color: AppColors.success),
              StatCard(
                  // হিসাব-করা অর্জিত ইনসেনটিভ (নিয়ম × অর্জন) —
                  // ক্লেইমের যোগফল নয়।
                  title: 'অর্জিত ইনসেনটিভ (হিসাব করা)',
                  value: Fmt.taka(p.totalIncentiveEarned),
                  icon: Icons.payments_outlined,
                  color: AppColors.warning),
              StatCard(
                  title: 'পেন্ডিং ক্লেইম',
                  value: '${p.pendingClaims} টি',
                  icon: Icons.pending_actions_outlined,
                  color: AppColors.danger),
            ],
          ),
          const SizedBox(height: 20),
          const Text('কিস্তি বিক্রি (EMI) — পার্টনার সেটেলমেন্ট',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              StatCard(
                  title: 'কিস্তি বিক্রি',
                  value: '${p.totalInstallmentSalesCount} টি',
                  icon: Icons.phone_android_outlined,
                  color: AppColors.primary),
              StatCard(
                  title: 'ডাউন পেমেন্ট পাওয়া',
                  value: Fmt.taka(p.totalDownPaymentReceived),
                  icon: Icons.payments_outlined,
                  color: AppColors.success),
              StatCard(
                  title: 'পার্টনার ব্যাংকে দিয়েছে',
                  value: Fmt.taka(p.totalPartnerReceived),
                  icon: Icons.account_balance_outlined,
                  color: AppColors.info),
              StatCard(
                  title:
                      'ব্যাংকে আসা বাকি${p.overdueSettlementCount > 0 ? ' (মেয়াদোত্তীর্ণ ${p.overdueSettlementCount} টি)' : ''}',
                  value: Fmt.taka(p.totalPartnerOutstanding),
                  icon: Icons.pending_actions_outlined,
                  color: p.overdueSettlementCount > 0
                      ? AppColors.danger
                      : AppColors.warning),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'বিস্তারিত দেখতে নিচের "কিস্তি" ট্যাবে যান — প্রতিটি '
            'বিক্রির পাওনা, ব্যাংক রিসিট ও কত দিন বকেয়া সেখানে আছে।',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          Card(
            color: AppColors.primarySoft,
            child: ListTile(
              leading: const Icon(Icons.backup_outlined,
                  color: AppColors.primaryDark, size: 28),
              title: const Text('ডেটা সুরক্ষা',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text(
                  'সব ডেটা একটিমাত্র ডাটাবেজে সেভ থাকে। নিয়মিত ব্যাকআপ নিয়ে রাখুন।'),
              trailing: const Icon(Icons.chevron_right,
                  color: AppColors.primaryDark),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const SettingsScreen()),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('ব্র্যান্ড অনুযায়ী অগ্রগতি — ${TrackerProvider.monthLabel(month)}',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...kBrands.map((b) {
            final t = p.targetFor(b.id, month) ??
                BrandTarget(brandId: b.id, month: month);
            return BrandCard(
              brand: b,
              target: t,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => BrandDetailScreen(brand: b)),
              ),
            );
          }),
        ],
      ),
    );
  }
}
