import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../data/models/policy.dart';
import '../../data/providers/tracker_provider.dart';

/// ফাইন্যান্স পার্টনারদের তালিকা — কোন ব্র্যান্ডের জন্য কোন
/// পার্টনার, ডাউন পেমেন্ট, মেয়াদ, ফি ও সতর্কতা, উৎসসহ।
/// গবেষণা: ২ ডিসেম্বর ২০২৬। কোনো পার্টনারই ব্যাংকে টাকা
/// জমার প্রকাশিত সময় জানায়নি — সেটি প্রতিটি কার্ডে লেখা আছে।
///
/// প্রতিটি পার্টনারের চুক্তি অনুযায়ী সেটেলমেন্ট SLA (কত দিনে
/// ব্যাংকে টাকা আসবে) এখান থেকে বসানো যায় — না জানা থাকলে
/// 'সেট করা হয়নি' থাকে, কখনো বানানো দিন বসানো হয় না।
class PartnersScreen extends StatefulWidget {
  const PartnersScreen({super.key});

  @override
  State<PartnersScreen> createState() => _PartnersScreenState();
}

class _PartnersScreenState extends State<PartnersScreen> {
  String _brandNames(List<String> ids) {
    if (ids.isEmpty) return 'কোনো ব্র্যান্ডের জন্য যাচাই হয়নি';
    if (ids.length >= 8) return 'সব ৮টি ব্র্যান্ড';
    return ids
        .map((id) => kBrands
            .firstWhere((b) => b.id == id,
                orElse: () => kBrands.first)
            .name)
        .join(', ');
  }

  Color _badgeColor(PartnerVerification v) => switch (v) {
        PartnerVerification.verified => Colors.green,
        PartnerVerification.general => Colors.teal,
        PartnerVerification.notFound => Colors.red,
        PartnerVerification.notEmi => Colors.red,
      };

  /// SLA দিন + নোট বদলানোর ডায়ালগ। খালি রাখলে SLA সেট করা
  /// হয়নি বলে ধরা হয় (null) — বানানো মান বসানো হয় না।
  Future<void> _editSla(
      BuildContext context, FinancePartnerInfo partner) async {
    final provider = context.read<TrackerProvider>();
    final current = provider.partnerSettings[partner.id];
    final daysController = TextEditingController(
        text: current?.slaDays == null ? '' : '${current!.slaDays}');
    final noteController = TextEditingController(text: current?.note ?? '');
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${partner.nameBn} — সেটেলমেন্ট SLA'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'চুক্তিতে লেখা সময় অনুযায়ী কত দিনে ব্যাংকে টাকা '
                'আসবে, তা বসান। না জানা থাকলে খালি রাখুন — '
                'তাহলে নতুন বিক্রিতে সম্ভাব্য তারিখ নিজে থেকেই '
                'বসবে না।',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: daysController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'SLA (দিন) — খালি থাকলে সেট করা হয়নি',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'নোট (ঐচ্ছিক) — যেমন: চুক্তির ধারা / ফি',
                  border: OutlineInputBorder(),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!,
                    style: const TextStyle(
                        color: Colors.red, fontWeight: FontWeight.w600)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () {
                final text = daysController.text.trim();
                int? days;
                if (text.isNotEmpty) {
                  days = int.tryParse(text);
                  if (days == null || days <= 0 || days > 365) {
                    setDialogState(() => error =
                        'SLA দিনে ১ থেকে ৩৬৫-এর মধ্যে সংখ্যা লিখুন, বা খালি রাখুন');
                    return;
                  }
                }
                final note = noteController.text.trim();
                if (days == null && note.isEmpty) {
                  provider.removePartnerSetting(partner.id);
                } else {
                  provider.savePartnerSetting(PartnerSetting(
                    partnerId: partner.id,
                    slaDays: days,
                    note: note,
                  ));
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('সংরক্ষণ করুন'),
            ),
          ],
        ),
      ),
    );
    daysController.dispose();
    noteController.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('পার্টনার সেটিং সংরক্ষণ হয়েছে')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TrackerProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('ফাইন্যান্স পার্টনার')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: const Text(
              'সবচেয়ে গুরুত্বপূর্ণ: কোনো পার্টনারই দোকানের ব্যাংক '
              'অ্যাকাউন্টে বাকি টাকা কত দিনে জমা হবে, তা প্রকাশ্যে '
              'জানায়নি। তাই চুক্তি করার সময় লিখিতভাবে জেনে নিন — '
              'কত দিনে টাকা আসবে, কত ফি কাটা হবে, আর ক্রেতা খেলাপ '
              'করলে টাকা ফেরত নেওয়া (clawback) হবে কি না। প্রতিটি '
              'বিক্রিতে সম্ভাব্য জমার তারিখ বসিয়ে রাখলে এই অ্যাপ '
              'নিজে থেকেই বকেয়া ও মেয়াদোত্তীর্ণ বিক্রি দেখিয়ে দেবে।',
              style: TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          const Text('ব্র্যান্ড অনুযায়ী কোন পার্টনার',
              style:
                  TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          ...kBrands.map((b) {
            final verified = kFinancePartners
                .where((e) =>
                    e.verification == PartnerVerification.verified &&
                    e.covers(b.id))
                .map((e) => e.name)
                .toList();
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: b.color,
                  child: Text(b.name[0],
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold)),
                ),
                title: Text(b.name),
                subtitle: Text(verified.isEmpty
                    ? 'নির্দিষ্ট কার্ডলেস পার্টনার পাওয়া যায়নি — ব্যাংক কার্ড EMI-ই যাচাই করা পথ'
                    : verified.join(', ')),
              ),
            );
          }),
          const SizedBox(height: 20),
          const Text('সব পার্টনারের বিবরণ',
              style:
                  TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          ...kFinancePartners.map((e) {
            final setting = provider.partnerSettings[e.id];
            final slaDays = setting?.slaDays;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: e.color,
                          child: Text(e.name[0],
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(e.nameBn,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: _badgeColor(e.verification)
                                .withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(e.verification.labelBn,
                              style: TextStyle(
                                  color: _badgeColor(e.verification),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('ব্র্যান্ড: ${_brandNames(e.brandIds)}'),
                    Text('ডাউন পেমেন্ট: ${e.downPaymentNote}'),
                    Text('মেয়াদ: ${e.tenureNote}'),
                    Text('ব্যাংকে জমা: ${e.settlementNote}'),
                    const SizedBox(height: 6),
                    Text(e.feeNote,
                        style:
                            const TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text('সেটেলমেন্ট SLA (চুক্তি অনুযায়ী)',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700)),
                              ),
                              TextButton.icon(
                                onPressed: () => _editSla(context, e),
                                icon: const Icon(Icons.edit_outlined,
                                    size: 16),
                                label: const Text('বদলান'),
                              ),
                            ],
                          ),
                          Text(
                            slaDays == null
                                ? 'সেট করা হয়নি — চুক্তি দেখে দিন বসান, তাহলে নতুন বিক্রিতে সম্ভাব্য জমার তারিখ নিজে থেকেই বসবে।'
                                : 'ব্যাংকে টাকা আসবে $slaDays দিনের মধ্যে (চুক্তি অনুযায়ী)',
                            style: const TextStyle(fontSize: 13),
                          ),
                          if (setting != null && setting.note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('নোট: ${setting.note}',
                                  style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 13)),
                            ),
                        ],
                      ),
                    ),
                    if (e.sourceUrl.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('উৎস: ${e.sourceUrl}',
                          style: const TextStyle(
                              color: Colors.blue, fontSize: 11)),
                    ],
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 12),
          const Text(
            'তথ্যসূত্র: অনলাইন গবেষণা, ২ ডিসেম্বর ২০২৬। শর্ত '
            'বদলাতে পারে — চুক্তির আগে পার্টনারের কাছ থেকে '
            'বর্তমান শর্ত লিখিতভাবে নিন।',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
