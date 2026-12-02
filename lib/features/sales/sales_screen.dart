// প্রোভাইডারের যে সদস্যগুলো এই স্ক্রিনের দরকার (শেয়ার্ড কন্ট্রাক্ট):
//   provider.salesRecords (List<SaleRecord>)
//   provider.installmentSales (List<InstallmentSale>) — EMI সেটেলমেন্ট অবস্থা
//   provider.removeSaleRecord(String id)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/installment_sale.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../../data/receipts/sale_receipt.dart';
import '../installments/edit_installment_sale_screen.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';
import 'add_sale_screen.dart';
import 'sale_profit_box.dart';

/// সব বিক্রির তালিকা — নগদ + কিস্তি (EMI) একসঙ্গে।
/// ট্যাপ করলে বিস্তারিত দেখা যায়; EMI বিক্রিতে সংশ্লিষ্ট
/// কিস্তি-বিক্রির সেটেলমেন্ট অবস্থাও দেখানো হয়।
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _S();
}

class _S extends State<SalesScreen> {
  String typeFilter = 'all';
  String brandFilter = 'all';
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String _brandName(String brandId) => kBrands
      .firstWhere((b) => b.id == brandId, orElse: () => kBrands.first)
      .name;

  bool _match(SaleRecord s) {
    if (typeFilter == 'cash' && s.saleType != SaleType.cash) return false;
    if (typeFilter == 'emi' && s.saleType != SaleType.emi) return false;
    if (brandFilter != 'all' && s.brandId != brandFilter) return false;
    final q = search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return s.model.toLowerCase().contains(q) ||
        s.imei.toLowerCase().contains(q) ||
        s.customerName.toLowerCase().contains(q) ||
        s.customerPhone.toLowerCase().contains(q);
  }

  InstallmentSale? _linkedEmiSale(TrackerProvider p, SaleRecord s) {
    if (s.installmentSaleId == null) return null;
    final matches = p.installmentSales
        .where((e) => e.id == s.installmentSaleId)
        .toList();
    return matches.isEmpty ? null : matches.first;
  }

  /// বিক্রির দোকানের নাম — shopId দিয়ে দোকান পাওয়া না গেলে
  /// (বা shopId না থাকলে) 'Firoza Enterprise'।
  String _shopName(TrackerProvider p, SaleRecord s) {
    if (s.shopId.isEmpty) return 'Firoza Enterprise';
    final matches = p.shops.where((e) => e.id == s.shopId).toList();
    if (matches.isEmpty || matches.first.name.trim().isEmpty) {
      return 'Firoza Enterprise';
    }
    return matches.first.name;
  }

  Future<void> _deleteSale(TrackerProvider p, SaleRecord s) async {
    // প্রতিরক্ষামূলক যাচাই — বোতাম লুকানো থাকলেও হ্যান্ডলার
    // থেকে মুছতে পারবে না (UI-স্তরের গেট, role_guard দেখুন)।
    if (!canCurrentUserDelete(context)) {
      showNoPermissionMessage(context);
      return;
    }
    final isEmi = s.saleType == SaleType.emi;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('বিক্রিটি মুছে ফেলবেন?'),
        content: Text(isEmi
            ? 'এই বিক্রির রেকর্ডটি মুছে যাবে। মনে রাখবেন: এর সঙ্গে '
                'যুক্ত কিস্তি-বিক্রির রেকর্ডটি আলাদাভাবে মুছতে হবে — '
                'সেটি এখান থেকে স্বয়ংক্রিয়ভাবে মোছা হবে না। '
                'কিস্তি-বিক্রি মুছতে কিস্তি বিক্রির তালিকায় গিয়ে '
                'সেই বিক্রিটি মুছুন।'
            : 'এই বিক্রির রেকর্ডটি মুছে যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('না')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    p.removeSaleRecord(s.id);
    if (mounted) Navigator.pop(context);
  }

  void _showDetail(TrackerProvider p, SaleRecord s) {
    // ডায়ালগটি প্রোভাইডার দেখে (watch) — ক্রয়মূল্য বদলালে
    // notifyListeners-এ ডায়ালগের ভেতরের লাভের বাক্সও আবার
    // আঁকা হয় (SaleProfitBox নিজেও watch করে)।
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final pw = dialogContext.watch<TrackerProvider>();
        final found =
            pw.salesRecords.where((e) => e.id == s.id).toList();
        final cur = found.isEmpty ? s : found.first;
        final emiSale = _linkedEmiSale(pw, cur);
        Widget row(String label, String value, {bool bold = false}) =>
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label,
                      style:
                          const TextStyle(color: AppColors.textSecondary)),
                  Flexible(
                    child: Text(value,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontWeight: bold
                                ? FontWeight.w800
                                : FontWeight.w600)),
                  ),
                ],
              ),
            );
        return AlertDialog(
        title: Text(cur.model),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              row('ধরন', cur.saleType.labelBn),
              row('ব্র্যান্ড', _brandName(cur.brandId)),
              if (cur.imei.isNotEmpty) row('IMEI', cur.imei),
              row('ক্রেতা', cur.customerName),
              if (cur.customerPhone.isNotEmpty)
                row('ক্রেতার মোবাইল', cur.customerPhone),
              row('বিক্রির তারিখ', Fmt.date(cur.saleDate)),
              row('মোট দাম', Fmt.taka(cur.totalPrice), bold: true),
              row(
                  cur.saleType == SaleType.emi
                      ? 'ডাউন পেমেন্ট (সঙ্গে সঙ্গে পাওয়া)'
                      : 'পরিশোধ করা হয়েছে',
                  Fmt.taka(cur.amountPaid)),
              row('বাকি', Fmt.taka(cur.outstanding), bold: true),
              const SizedBox(height: 12),
              // লাভের হিসাব — বিক্রয়মূল্য এখানে পুরো দাম
              // (EMI-তে ডাউন পেমেন্ট + পার্টনারের পাওনা),
              // শুধু ডাউন পেমেন্ট নয়।
              SaleProfitBox(sale: cur),
              if (cur.saleType == SaleType.emi && cur.partnerId.isNotEmpty)
                row('ফাইন্যান্স পার্টনার',
                    partnerNameFor(cur.partnerId, '')),
              if (emiSale != null) ...[
                const Divider(height: 24),
                const Text('কিস্তি সেটেলমেন্টের অবস্থা',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                row('অবস্থা', emiSale.status().labelBn),
                row('পার্টনারের কাছে পাওনা', Fmt.taka(emiSale.partnerDue)),
                row('ব্যাংকে এসেছে', Fmt.taka(emiSale.partnerReceived)),
                row('এখনো বাকি', Fmt.taka(emiSale.partnerOutstanding),
                    bold: true),
                const SizedBox(height: 8),
                const Text(
                  'ক্রেতার কাছ থেকে কিস্তি আদায় করা ফাইন্যান্স '
                  'কোম্পানির দায়িত্ব — এই অ্যাপে ক্রেতার কিস্তি '
                  'আদায় রাখা হয় না।',
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
              if (cur.saleType == SaleType.emi && emiSale == null) ...[
                const SizedBox(height: 8),
                const Text(
                  'এই EMI বিক্রির সঙ্গে যুক্ত কিস্তি-বিক্রির রেকর্ডটি '
                  'পাওয়া যাচ্ছে না (আগে আলাদাভাবে মোছা হয়ে থাকতে '
                  'পারে)।',
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
              if (cur.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('নোট: ${cur.note}',
                    style: const TextStyle(
                        color: AppColors.textSecondary)),
              ],
              if (cur.saleType == SaleType.emi) ...[
                const SizedBox(height: 12),
                const Text(
                  'এই বিক্রি মুছলে যুক্ত কিস্তি-বিক্রির রেকর্ডটি '
                  'আলাদাভাবে মুছতে হবে — সেটি স্বয়ংক্রিয়ভাবে '
                  'মোছা হয় না।',
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              SaleReceipt.showShareSheet(
                context,
                SaleReceipt.forSaleRecord(
                  sale: cur,
                  emiSale: emiSale,
                  shopName: _shopName(pw, cur),
                ),
              );
            },
            icon: const Icon(Icons.receipt_outlined, size: 18),
            label: const Text('রসিদ'),
          ),
          if (cur.saleType == SaleType.emi && emiSale != null)
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        EditInstallmentSaleScreen(sale: emiSale),
                  ),
                );
              },
              child: const Text('EMI বিক্রি এডিট করুন'),
            ),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('বন্ধ করুন')),
          // মোছা — শুধু অ্যাডমিন ও ম্যানেজার। স্টাফের কাছে
          // বোতাম দেখায় না, বদলে নিচে বাংলায় কারণ লেখা থাকে।
          if (canCurrentUserDelete(dialogContext))
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger),
              onPressed: () => _deleteSale(pw, cur),
              child: const Text('বিক্রিটি মুছুন'),
            )
          else
            const Text(
              'স্টাফ বিক্রি মুছতে পারবেন না — অ্যাডমিন বা '
              'ম্যানেজার দরকার।',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            ),
        ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final list = p.salesRecords.where(_match).toList();
    final cashCount =
        p.salesRecords.where((e) => e.saleType == SaleType.cash).length;
    final emiCount =
        p.salesRecords.where((e) => e.saleType == SaleType.emi).length;

    return Scaffold(
      appBar: AppBar(title: const Text('বিক্রি')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddSaleScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('নতুন বিক্রি'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: search,
            decoration: const InputDecoration(
              labelText: 'খুঁজুন — মডেল, IMEI, ক্রেতা বা ফোন নম্বর',
              prefixIcon: Icon(Icons.search_outlined),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('all', 'সব (${p.salesRecords.length})',
                    typeFilter == 'all', () {
                  setState(() => typeFilter = 'all');
                }),
                _chip('cash', 'নগদ ($cashCount)', typeFilter == 'cash',
                    () {
                  setState(() => typeFilter = 'cash');
                }),
                _chip('emi', 'কিস্তি ($emiCount)', typeFilter == 'emi',
                    () {
                  setState(() => typeFilter = 'emi');
                }),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('all', 'সব ব্র্যান্ড', brandFilter == 'all', () {
                  setState(() => brandFilter = 'all');
                }),
                ...kBrands.map((b) => _chip(
                        b.id, b.name, brandFilter == b.id, () {
                      setState(() => brandFilter = b.id);
                    })),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (p.salesRecords.isEmpty)
            const SizedBox(
              height: 260,
              child: EmptyState(
                title: 'এখনো কোনো বিক্রি যোগ হয়নি',
                subtitle: 'নগদ বা কিস্তিতে মোবাইল বিক্রি হলে "নতুন '
                    'বিক্রি" চেপে যোগ করুন। কিস্তি বিক্রিতে ডাউন '
                    'পেমেন্ট ও পার্টনারের ব্যাংক জমার হিসাব আলাদা '
                    'রাখা হয়।',
                icon: Icons.point_of_sale_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 200,
              child: EmptyState(
                title: 'এই ফিল্টারে কোনো বিক্রি নেই',
                subtitle: 'অন্য ধরন, ব্র্যান্ড বা খোঁজার শব্দ বেছে দেখুন',
                icon: Icons.filter_alt_outlined,
              ),
            )
          else
            ...list.map((s) {
              final brand = kBrands.firstWhere(
                (b) => b.id == s.brandId,
                orElse: () => kBrands.first,
              );
              final isEmi = s.saleType == SaleType.emi;
              // প্রতি সারিতে ছোট লাভের লাইন — জানা থাকলে লাভ/ক্ষতি,
              // ক্রয়মূল্য অজানা হলে "লাভ অজানা" (কখনো ৳০ নয়)।
              final pr = p.profitForSale(s);
              final String profitLabel;
              final Color profitColor;
              if (pr.profit == null) {
                profitLabel = 'লাভ অজানা';
                profitColor = AppColors.textSecondary;
              } else if (pr.isLoss) {
                profitLabel = 'ক্ষতি ${Fmt.taka(-pr.profit!)}';
                profitColor = AppColors.danger;
              } else {
                profitLabel = 'লাভ ${Fmt.taka(pr.profit!)}';
                profitColor = AppColors.success;
              }
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        isEmi ? AppColors.info : AppColors.success,
                    child: Icon(
                        isEmi
                            ? Icons.credit_card_outlined
                            : Icons.payments_outlined,
                        color: Colors.white,
                        size: 20),
                  ),
                  title: Text(
                      '${s.model} • ${Fmt.taka(s.totalPrice)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      '${Fmt.date(s.saleDate)} • ${brand.name} • ${s.customerName}'
                      '${s.imei.isNotEmpty ? '\nIMEI: ${s.imei}' : ''}'
                      '\nপরিশোধ: ${Fmt.taka(s.amountPaid)}'
                      '${s.outstanding > 0 ? ' • বাকি: ${Fmt.taka(s.outstanding)}' : ''}'),
                  isThreeLine: true,
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Chip(
                        label: Text(s.saleType.labelBn,
                            style: const TextStyle(fontSize: 11)),
                        backgroundColor: isEmi
                            ? AppColors.infoSoft
                            : AppColors.successSoft,
                        side: BorderSide.none,
                      ),
                      const SizedBox(height: 4),
                      Text(profitLabel,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: profitColor)),
                    ],
                  ),
                  onTap: () => _showDetail(p, s),
                ),
              );
            }),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _chip(
      String value, String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}
