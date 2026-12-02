import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../audit/audit_log_screen.dart';
import '../backup/backup_management_screen.dart';
import '../claims/claims_screen.dart';
import '../customers/customers_screen.dart';
import '../directory/retailers_screen.dart';
import '../directory/shops_screen.dart';
import '../directory/staff_screen.dart';
import '../incentives/incentives_screen.dart';
import '../installments/partners_screen.dart';
import '../policies/policies_screen.dart';
import '../reports/reports_screen.dart';
import '../sales/sales_screen.dart';
import '../settings/settings_screen.dart';
import '../stock/stock_screen.dart';

/// "আরও" ট্যাব — কম-ব্যবহৃত অংশগুলো গুছিয়ে এক জায়গায়,
/// যাতে নিচের নেভিগেশন পরিষ্কার ও টাইডি থাকে (৫টি ট্যাব মাত্র)।
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <_MoreItem>[
      _MoreItem(
        icon: Icons.payments_outlined,
        color: AppColors.primary,
        soft: AppColors.primarySoft,
        title: 'ইনসেনটিভ',
        subtitle: 'রিটেইলার, ব্র্যান্ড শপ ও ডিলার হাউসের ইনসেনটিভ নিয়ম',
        page: const IncentivesScreen(),
      ),
      _MoreItem(
        icon: Icons.receipt_long_outlined,
        color: AppColors.warning,
        soft: AppColors.warningSoft,
        title: 'ক্লেইম',
        subtitle: 'ইনসেনটিভ ক্লেইমের অবস্থা — অপেক্ষমাণ / অনুমোদিত / পরিশোধিত',
        page: const ClaimsScreen(),
      ),
      _MoreItem(
        icon: Icons.bar_chart_outlined,
        color: AppColors.info,
        soft: AppColors.infoSoft,
        title: 'রিপোর্ট',
        subtitle: 'টার্গেট বনাম অর্জনের চার্ট ও পার্টনার সেটেলমেন্ট রিপোর্ট',
        page: const ReportsScreen(),
      ),
      _MoreItem(
        icon: Icons.handshake_outlined,
        color: AppColors.success,
        soft: AppColors.successSoft,
        title: 'ফাইন্যান্স পার্টনার',
        subtitle: 'কোন ব্র্যান্ডের জন্য কোন পার্টনার, শর্ত ও সতর্কতা',
        page: const PartnersScreen(),
      ),
      _MoreItem(
        icon: Icons.inventory_2_outlined,
        color: AppColors.primary,
        soft: AppColors.primarySoft,
        title: 'স্টক',
        subtitle: 'দোকানের স্টক — ব্র্যান্ড ও মডেল অনুযায়ী কত ফোন আছে',
        page: const StockScreen(),
      ),
      _MoreItem(
        icon: Icons.point_of_sale_outlined,
        color: AppColors.success,
        soft: AppColors.successSoft,
        title: 'বিক্রি',
        subtitle: 'নগদ ও কিস্তি (EMI) — সব বিক্রির তালিকা ও হিসাব',
        page: const SalesScreen(),
      ),
      _MoreItem(
        icon: Icons.people_outlined,
        color: AppColors.info,
        soft: AppColors.infoSoft,
        title: 'গ্রাহক',
        subtitle: 'ক্রেতাদের তালিকা ও প্রত্যেকের বিক্রির হিসাব',
        page: const CustomersScreen(),
      ),
      _MoreItem(
        icon: Icons.store_outlined,
        color: AppColors.primary,
        soft: AppColors.primarySoft,
        title: 'দোকান',
        subtitle: 'ব্র্যান্ড শপের তালিকা — প্রতিটি দোকান একটি ব্র্যান্ডের সঙ্গে যুক্ত',
        page: const ShopsScreen(),
      ),
      _MoreItem(
        icon: Icons.badge_outlined,
        color: AppColors.warning,
        soft: AppColors.warningSoft,
        title: 'স্টাফ',
        subtitle: 'দোকানের স্টাফ — নাম, পদবি ও কোন দোকানে কাজ করেন',
        page: const StaffScreen(),
      ),
      _MoreItem(
        icon: Icons.storefront_outlined,
        color: AppColors.success,
        soft: AppColors.successSoft,
        title: 'রিটেইলার',
        subtitle: 'খুচরা বিক্রেতাদের তালিকা — রিটেইলার-চ্যানেলের হিসাবের জন্য',
        page: const RetailersScreen(),
      ),
      _MoreItem(
        icon: Icons.policy_outlined,
        color: AppColors.info,
        soft: AppColors.infoSoft,
        title: 'পলিসি',
        subtitle: 'ব্র্যান্ডের পলিসি — শিরোনাম, লেখা ও কার্যকরের তারিখ',
        page: const PoliciesScreen(),
      ),
      _MoreItem(
        icon: Icons.backup_outlined,
        color: AppColors.primaryDark,
        soft: AppColors.primarySoft,
        title: 'ডেটা ও ব্যাকআপ',
        subtitle: 'একটিমাত্র ডাটাবেজ — এক ট্যাপে ব্যাকআপ, ডাউনলোড ও রিস্টোর',
        page: const SettingsScreen(),
      ),
      _MoreItem(
        icon: Icons.history_outlined,
        color: AppColors.info,
        soft: AppColors.infoSoft,
        title: 'অডিট লগ',
        subtitle: 'কে, কখন, কোন রেকর্ডে কী করলো — তৈরি, বদল ও মোছার হিসাব',
        page: const AuditLogScreen(),
      ),
      _MoreItem(
        icon: Icons.folder_copy_outlined,
        color: AppColors.primaryDark,
        soft: AppColors.primarySoft,
        title: 'ব্যাকআপ ব্যবস্থাপনা',
        subtitle: 'ব্যাকআপের তালিকা, checksum যাচাই, পুরোনো রেকর্ড মোছা ও রিস্টোর',
        page: const BackupManagementScreen(),
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('আরও')),
      body: ListView(
        padding: AppSpacing.page,
        children: [
          for (final item in items)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                leading: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: item.soft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(item.icon, color: item.color),
                ),
                title: Text(item.title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                subtitle: Text(item.subtitle),
                trailing: const Icon(Icons.chevron_right,
                    color: AppColors.textSecondary),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => item.page)),
              ),
            ),
        ],
      ),
    );
  }
}

class _MoreItem {
  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final String subtitle;
  final Widget page;
  const _MoreItem({
    required this.icon,
    required this.color,
    required this.soft,
    required this.title,
    required this.subtitle,
    required this.page,
  });
}
