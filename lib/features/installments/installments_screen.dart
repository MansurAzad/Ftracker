import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../data/models/installment_sale.dart';
import '../../core/constants/finance_partners.dart';
import '../../data/providers/tracker_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/search.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/installment_card.dart';
import '../../widgets/search_field.dart';
import '../../data/backup/backup_service.dart';
import '../../widgets/stat_card.dart';
import 'add_installment_sale_screen.dart';
import 'installment_detail_screen.dart';
import 'partners_screen.dart';

/// কিস্তিতে বিক্রি ও পার্টনার সেটেলমেন্টের মূল স্ক্রিন।
/// ডাউন পেমেন্ট সঙ্গে সঙ্গে পাওয়া; বাকি টাকা পার্টনার পরে
/// ব্যাংকে জমা দেয় — এখানে প্রতিটি বিক্রির বাকি টাকার
/// হিসাব, সম্ভাব্য জমার তারিখ ও কত দিন বকেয়া দেখা যায়।
class InstallmentsScreen extends StatefulWidget {
  const InstallmentsScreen({super.key});

  @override
  State<InstallmentsScreen> createState() => _S();
}

class _S extends State<InstallmentsScreen> {
  // all / pending / overdue / received
  String filter = 'all';
  String _query = '';

  bool _match(InstallmentSale s) {
    switch (filter) {
      case 'pending':
        return !s.isSettled;
      case 'overdue':
        return s.isOverdue();
      case 'received':
        return s.isSettled;
      default:
        return true;
    }
  }

  Future<void> _exportCsv(BuildContext context) async {
    final csv = context.read<TrackerProvider>().installmentCsv();
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('CSV (Excel-এ খোলা যাবে)'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: SelectableText(csv)),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('কপি করুন'),
          ),
          TextButton(
            onPressed: () async {
              final file = await BackupService.createCsvFile(
                  'firoza_installments', csv);
              await BackupService.shareFile(file,
                  text: 'কিস্তি বিক্রির হিসাব (CSV)');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('ফাইল ডাউনলোড'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('বন্ধ করুন'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    // খোঁজা ও অবস্থার ফিল্টার একসঙ্গে কাজ করে।
    final list = p.installmentSales
        .where(_match)
        .where((s) => matchesSaleQuery(s, _query))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('কিস্তি বিক্রি (EMI)'),
        actions: [
          IconButton(
            tooltip: 'ফাইন্যান্স পার্টনার',
            icon: const Icon(Icons.handshake_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PartnersScreen()),
            ),
          ),
          IconButton(
            tooltip: 'CSV এক্সপোর্ট',
            icon: const Icon(Icons.download_outlined),
            onPressed: p.installmentSales.isEmpty
                ? null
                : () => _exportCsv(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => const AddInstallmentSaleScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('নতুন কিস্তি বিক্রি'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
            children: [
              StatCard(
                title: 'মোট কিস্তি বিক্রি',
                value: '${p.totalInstallmentSalesCount} টি',
                icon: Icons.phone_android_outlined,
                color: Colors.teal,
              ),
              StatCard(
                title: 'ডাউন পেমেন্ট পাওয়া (সঙ্গে সঙ্গে)',
                value: Fmt.taka(p.totalDownPaymentReceived),
                icon: Icons.payments_outlined,
                color: Colors.green,
              ),
              StatCard(
                title: 'পার্টনার ব্যাংকে জমা দিয়েছে',
                value: Fmt.taka(p.totalPartnerReceived),
                icon: Icons.account_balance_outlined,
                color: Colors.blue,
              ),
              StatCard(
                title: 'ব্যাংকে আসা বাকি${p.overdueSettlementCount > 0 ? ' (মেয়াদোত্তীর্ণ ${p.overdueSettlementCount} টি)' : ''}',
                value: Fmt.taka(p.totalPartnerOutstanding),
                icon: Icons.pending_actions_outlined,
                color: p.overdueSettlementCount > 0
                    ? Colors.red
                    : Colors.orange,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'দায়িত্বের সীমানা: ক্রেতার কাছ থেকে কিস্তি আদায় করা '
            'ফাইন্যান্স কোম্পানির দায়িত্ব, Firoza-র নয়। এই স্ক্রিনে '
            'শুধু দোকানের প্রাপ্তি রাখা হয় — সঙ্গে সঙ্গে পাওয়া ডাউন '
            'পেমেন্ট, আর কোম্পানির কাছ থেকে ব্যাংকে আসা টাকা।',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          if (p.installmentSales.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('কোম্পানি অনুযায়ী মোট হিসাব',
                style:
                    TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            const Text(
              'ডাউন পেমেন্টের মোট আলাদা দেখানো হয়েছে — এটি কোম্পানির '
              'ব্যাংক জমার সঙ্গে মেশানো হয়নি।',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 8),
            ...p.partnerIdsWithSales.map((id) {
              final matches = p.installmentSales
                  .where((e) => e.partnerId == id)
                  .toList();
              final firstSale = matches.isNotEmpty ? matches.first : null;
              final name = partnerNameFor(
                  id, firstSale?.customPartnerName ?? '');
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 6),
                      Text(
                          'কোম্পানির কাছ থেকে মোট পাওনা: ${Fmt.taka(p.receivableForPartner(id))}'),
                      Text(
                          'কোম্পানি ব্যাংকে দিয়েছে: ${Fmt.taka(p.receivedForPartner(id))}'),
                      Text(
                          'কোম্পানির কাছে এখনো বাকি: ${Fmt.taka(p.outstandingForPartner(id))}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700)),
                      Text(
                          'আলাদা হিসাব — ডাউন পেমেন্ট পাওয়া (ক্রেতার কাছ থেকে, সঙ্গে সঙ্গে): ${Fmt.taka(p.downPaymentForPartner(id))}',
                          style:
                              const TextStyle(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 14),
          SearchField(
            hintText: 'IMEI, ক্রেতা, মোবাইল নম্বর, মডেল বা অ্যাপ্লিকেশন আইডি দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('all', 'সব'),
                _chip('pending', 'জমা বাকি'),
                _chip('overdue', 'সময় পেরিয়ে গেছে'),
                _chip('received', 'পুরো জমা হয়েছে'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (p.installmentSales.isEmpty)
            const SizedBox(
              height: 260,
              child: EmptyState(
                title: 'এখনো কোনো কিস্তি বিক্রি যোগ হয়নি',
                subtitle: 'ব্র্যান্ড শপ থেকে ফাইন্যান্স পার্টনারের '
                    'মাধ্যমে কিস্তিতে মোবাইল বিক্রি হলে এখানে যোগ '
                    'করুন। ডাউন পেমেন্ট সঙ্গে সঙ্গে পাবেন, বাকি '
                    'টাকা পার্টনার ব্যাংকে জমা দিলে রিসিট যোগ করে '
                    'হিসাব মেলাতে পারবেন।',
                icon: Icons.credit_card_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 200,
              child: EmptyState(
                title: 'এই ফিল্টার বা খোঁজায় কোনো বিক্রি নেই',
                subtitle: 'অন্য ফিল্টার বা খোঁজার শব্দ বেছে দেখুন',
                icon: Icons.filter_alt_outlined,
              ),
            )
          else
            ...list.map((s) => InstallmentCard(
                  sale: s,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            InstallmentDetailScreen(saleId: s.id)),
                  ),
                )),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _chip(String value, String label) {
    final selected = filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => filter = value),
      ),
    );
  }
}
