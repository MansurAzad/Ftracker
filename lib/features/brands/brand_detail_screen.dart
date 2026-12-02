import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/installment_card.dart';
import '../policies/add_policy_screen.dart';
import '../policies/policies_screen.dart';

class BrandDetailScreen extends StatelessWidget {
  final BrandInfo brand;
  const BrandDetailScreen({super.key, required this.brand});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final t = p.targetFor(brand.id, p.selectedMonth) ??
        BrandTarget(brandId: brand.id, month: p.selectedMonth);
    final inc = p.incentives.where((e) => e.brandId == brand.id).toList();
    final policies = p.policiesForBrand(brand.id);
    final emiSales = p.salesForBrand(brand.id);
    final emiPartners = kFinancePartners
        .where((e) =>
            e.verification == PartnerVerification.verified &&
            e.covers(brand.id))
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text(brand.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: brand.color,
                borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(brand.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800)),
                Text('${brand.nameBn} • ${brand.tagline}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 14),
                Text(
                    'অর্জন ${Fmt.qty(t.achievedQty)} / টার্গেট ${Fmt.qty(t.targetQty)} পিস',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('ইনসেনটিভ নিয়ম',
              style:
                  TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          if (inc.isEmpty)
            const SizedBox(
              height: 120,
              child: EmptyState(
                  title: 'এখনো কোনো ইনসেনটিভ যোগ হয়নি',
                  subtitle:
                      'ইনসেনটিভ ট্যাব থেকে এই ব্র্যান্ডের নিয়ম যোগ করুন'),
            )
          else
            ...inc.map((e) => ListTile(
                  title: Text(e.title),
                  subtitle: Text('${e.type.labelBn} • ${e.period}'),
                  trailing: Text(Fmt.taka(e.amountPerUnit)),
                )),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text('পলিসি',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              TextButton.icon(
                icon: const Icon(Icons.policy_outlined, size: 18),
                label: Text(
                    'সব পলিসি (${policies.length}টি)'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          PoliciesScreen(brandId: brand.id)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (policies.isEmpty)
            const Text(
              'এই ব্র্যান্ডের কোনো পলিসি এখনো যোগ হয়নি — '
              'উপরে "সব পলিসি" থেকে কোম্পানির দেওয়া পলিসি '
              'যোগ করুন। কোনো তথ্য নিশ্চিত না হলে অনুমান করে '
              'লিখবেন না।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            ...policies.map((e) => Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: Icon(Icons.policy_outlined,
                          color: AppColors.primaryDark),
                    ),
                    title: Text(e.title),
                    subtitle: Text(
                      'কার্যকর: ${e.effectiveFrom == null ? 'তারিখ নেই' : Fmt.date(e.effectiveFrom!)}'
                      '${e.body.isNotEmpty ? '\n${e.body}' : ''}',
                    ),
                    isThreeLine: e.body.isNotEmpty,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              AddPolicyScreen(existing: e)),
                    ),
                  ),
                )),
          const SizedBox(height: 20),
          const Text('কিস্তি (EMI) — ফাইন্যান্স পার্টনার',
              style:
                  TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          if (emiPartners.isEmpty)
            const Text(
              'এই ব্র্যান্ডের জন্য নির্দিষ্ট কার্ডলেস EMI পার্টনার '
              'পাওয়া যায়নি — ব্যাংক কার্ড EMI-ই যাচাই করা পথ। '
              'বিস্তারিত "ফাইন্যান্স পার্টনার" পেজে দেখুন।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            ...emiPartners.map((e) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: e.color,
                      child: Text(e.name[0],
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ),
                    title: Text(e.nameBn),
                    subtitle:
                        Text('${e.downPaymentNote} • ${e.tenureNote}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const PartnersScreen()),
                    ),
                  ),
                )),
          const SizedBox(height: 12),
          Text(
              'এই ব্র্যান্ডের কিস্তি বিক্রি (${emiSales.length} টি) — '
              'ব্যাংকে বাকি ${Fmt.taka(p.outstandingForBrand(brand.id))}',
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          if (emiSales.isEmpty)
            const Text(
              'এই ব্র্যান্ডের কোনো কিস্তি বিক্রি এখনো যোগ হয়নি। '
              'কিস্তি ট্যাব থেকে যোগ করুন।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            ...emiSales.map((s) => InstallmentCard(
                  sale: s,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            InstallmentDetailScreen(saleId: s.id)),
                  ),
                )),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
