import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/installment_sale.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../../data/receipts/sale_receipt.dart';
import '../../widgets/installment_card.dart';
import '../../widgets/role_guard.dart';
import '../sales/sale_profit_box.dart';
import 'edit_installment_sale_screen.dart';
import 'partners_screen.dart';
import 'record_receipt_screen.dart';

/// একটি কিস্তি-বিক্রির বিস্তারিত: টাকার পুরো ভাগ, পার্টনারের
/// তথ্য, ব্যাংক রিসিটের তালিকা ও কত দিনে টাকা এলো / বকেয়া।
class InstallmentDetailScreen extends StatelessWidget {
  final String saleId;
  const InstallmentDetailScreen({super.key, required this.saleId});

  /// সংরক্ষিত ডকুমেন্ট খোলে — ছবি হলে ডায়ালগে দেখায়,
  /// PDF/অন্য ফাইল হলে শেয়ার শিট দিয়ে খোলা/পাঠানো যায়।
  /// (claims_screen.dart-এর _openDocument-এর মতোই।)
  Future<void> _openDocument(BuildContext context, String path) async {
    final file = File(path);
    if (!await file.exists()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('ডকুমেন্ট ফাইলটি ফোনে পাওয়া যায়নি')),
        );
      }
      return;
    }
    final ext = path.split('.').last.toLowerCase();
    const imageExts = {'jpg', 'jpeg', 'png', 'gif', 'webp'};
    if (imageExts.contains(ext)) {
      await showDialog<void>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: Text(path.split('/').last),
          content: Image.file(file),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('বন্ধ করুন'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(dCtx);
                Share.shareXFiles([XFile(path)]);
              },
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text('শেয়ার করুন'),
            ),
          ],
        ),
      );
    } else {
      await Share.shareXFiles([XFile(path)]);
    }
  }

  /// এই কিস্তি-বিক্রির লাভের বাক্স। বিক্রির তালিকায় যুক্ত
  /// SaleRecord থাকলে সেটি দিয়ে হিসাব হয় — ক্রয়মূল্য
  /// বসানো/বদলানো যায়, আর স্ক্রিনটি প্রোভাইডার দেখে
  /// (watch) বলে সেভের পর লাভ নিজে থেকে আপডেট হয়।
  /// যুক্ত রেকর্ড না থাকলে (কিস্তি তালিকা থেকে যোগ করা
  /// পুরোনো বিক্রি) IMEI দিয়ে স্টক মিলিয়ে শুধু দেখার
  /// হিসাব বানানো হয় — ক্রয়মূল্য বসানো যায় না, কারণ
  /// রাখার জায়গা (SaleRecord) নেই। বিক্রয়মূল্য সবসময়
  /// পুরো দাম (sale.totalPrice), শুধু ডাউন পেমেন্ট নয়।
  Widget _profitBox(TrackerProvider p, InstallmentSale sale) {
    final linked = p.salesRecords
        .where((e) => e.installmentSaleId == sale.id)
        .toList();
    if (linked.isNotEmpty) {
      return SaleProfitBox(sale: linked.first);
    }
    String stockId = '';
    for (final item in p.stockItems) {
      if (item.imei.isNotEmpty && item.imei == sale.imei) {
        stockId = item.id;
        break;
      }
    }
    return SaleProfitBox(
      sale: SaleRecord(
        id: '',
        brandId: sale.brandId,
        model: sale.model,
        imei: sale.imei,
        saleDate: sale.saleDate,
        saleType: SaleType.emi,
        totalPrice: sale.totalPrice,
        amountPaid: sale.downPayment,
        partnerId: sale.partnerId,
        installmentSaleId: sale.id,
        stockItemId: stockId,
      ),
      editable: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final matches =
        p.installmentSales.where((e) => e.id == saleId).toList();
    if (matches.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('কিস্তি বিক্রি')),
        body: const Center(child: Text('এই বিক্রিটি আর নেই')),
      );
    }
    final sale = matches.first;
    // মোছা — শুধু অ্যাডমিন ও ম্যানেজার; স্টাফের কাছে মুছুন
    // বোতাম নিষ্ক্রিয় থাকে, টুলটিপে বাংলায় কারণ দেখায়।
    final canDelete = canCurrentUserDelete(context);
    final brand = kBrands.firstWhere(
      (b) => b.id == sale.brandId,
      orElse: () => kBrands.first,
    );
    final partner = partnerById(sale.partnerId);
    final status = sale.status();
    final settleDays = sale.settlementDays;

    Widget row(String label, String value, {bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: AppColors.textSecondary)),
              Text(value,
                  style: TextStyle(
                      fontWeight:
                          bold ? FontWeight.w800 : FontWeight.w600)),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(sale.model),
        actions: [
          IconButton(
            tooltip: 'বিক্রিটি সম্পাদনা করুন',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      EditInstallmentSaleScreen(sale: sale)),
            ),
          ),
          IconButton(
            tooltip: canDelete
                ? 'বিক্রিটি মুছুন'
                : 'মুছতে অ্যাডমিন বা ম্যানেজার হতে হবে',
            icon: const Icon(Icons.delete_outline),
            onPressed: canDelete
                ? () async {
                    if (!canCurrentUserDelete(context)) {
                      showNoPermissionMessage(context);
                      return;
                    }
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('বিক্রিটি মুছে ফেলবেন?'),
                  content: const Text(
                      'এই কিস্তি-বিক্রি ও তার সব ব্যাংক রিসিট মুছে যাবে।'),
                  actions: [
                    TextButton(
                        onPressed: () =>
                            Navigator.pop(context, false),
                        child: const Text('না')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, true),
                        child: const Text('মুছুন')),
                  ],
                ),
              );
              if (ok == true && context.mounted) {
                context
                    .read<TrackerProvider>()
                    .removeInstallmentSale(sale.id);
                Navigator.pop(context);
              }
                  }
                : null,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: brand.color,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${brand.name} • ${sale.model}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800)),
                Text(
                  '${sale.customerName}'
                  '${sale.customerPhone.isNotEmpty ? ' • ${sale.customerPhone}' : ''}'
                  ' • ${partnerNameFor(sale.partnerId, sale.customPartnerName)}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 10),
                Chip(
                  label: Text(status.labelBn),
                  backgroundColor:
                      settlementColor(status).withValues(alpha: .9),
                  labelStyle: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700),
                  side: BorderSide.none,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('টাকার হিসাব',
              style:
                  TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          row('নগদ দাম', Fmt.taka(sale.cashPrice)),
          if (sale.emiPrice > 0 && sale.emiPrice != sale.cashPrice)
            row('কিস্তির দাম', Fmt.taka(sale.emiPrice)),
          row('মোট দাম', Fmt.taka(sale.totalPrice), bold: true),
          row(
              'ডাউন পেমেন্ট (সঙ্গে সঙ্গে পাওয়া, ${sale.downPaymentMethod})',
              '${Fmt.taka(sale.downPayment)} (${Fmt.percent(sale.downPaymentPercent)})'),
          row('পার্টনারের কাছ থেকে পাওনা', Fmt.taka(sale.partnerDue)),
          row('ব্যাংকে এসেছে', Fmt.taka(sale.partnerReceived)),
          row('এখনো বাকি', Fmt.taka(sale.partnerOutstanding),
              bold: true),
          const SizedBox(height: 12),
          _profitBox(p, sale),
          if (sale.receipts
                  .fold(0.0, (s, r) => s + r.feeAmount) >
              0)
            row(
                'রিসিটে মোট ফি/কাটা',
                Fmt.taka(sale.receipts
                    .fold(0.0, (s, r) => s + r.feeAmount))),
          const Divider(height: 24),
          row('বিক্রির তারিখ', Fmt.date(sale.saleDate)),
          // এই বিক্রির সময়ের SLA (বিক্রির সঙ্গে সংরক্ষিত);
          // পুরোনো বিক্রিতে না থাকলে পার্টনারের বর্তমান সেটিং।
          row(
              'চুক্তির SLA (সেটেলমেন্ট সময়সীমা)',
              (sale.partnerSlaDays ??
                          p.slaDaysForPartner(sale.partnerId)) ==
                      null
                  ? 'সেট করা হয়নি'
                  : '${sale.partnerSlaDays ?? p.slaDaysForPartner(sale.partnerId)} দিন'),
          row('কোম্পানির কিস্তির মেয়াদ (চুক্তির তথ্য)',
              '${sale.tenureMonths} মাস'),
          if (sale.partnerApplicationId.isNotEmpty)
            row('অ্যাপ্লিকেশন / লোন আইডি', sale.partnerApplicationId),
          if (sale.imei.isNotEmpty) row('IMEI', sale.imei),
          if (sale.expectedSettlementDate != null)
            row('সম্ভাব্য জমার তারিখ',
                Fmt.date(sale.expectedSettlementDate!)),
          if (settleDays != null)
            row('পুরো টাকা আসতে লেগেছে',
                settleDays == 0 ? 'একই দিনে' : '$settleDays দিন')
          else if (!sale.isSettled)
            row('বকেয়া আছে', '${sale.daysSinceSale()} দিন ধরে'),
          if (sale.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('নোট: ${sale.note}',
                style: const TextStyle(color: AppColors.textSecondary)),
          ],
          const SizedBox(height: 10),
          const Text(
            'দ্রষ্টব্য: ক্রেতার কিস্তি আদায় ফাইন্যান্স কোম্পানির '
            'দায়িত্ব। এখানে শুধু দোকানের প্রাপ্তি রাখা হয় — ডাউন '
            'পেমেন্ট ও কোম্পানির ব্যাংক জমা।',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => SaleReceipt.showShareSheet(
              context,
              SaleReceipt.forEmiSale(sale: sale),
            ),
            icon: const Icon(Icons.receipt_outlined, size: 18),
            label: const Text('রসিদ'),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text('ব্যাংক রিসিট',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              if (!sale.isSettled)
                FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            RecordReceiptScreen(saleId: sale.id)),
                  ),
                  icon: const Icon(Icons.account_balance, size: 18),
                  label: const Text('টাকা এসেছে'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (sale.receipts.isEmpty)
            const Text(
              'এখনো পার্টনারের টাকা ব্যাংকে আসেনি। টাকা এলেই '
              '"টাকা এসেছে" চেপে তারিখ ও ব্যাংক রেফারেন্সসহ '
              'রিসিট যোগ করুন — তাহলেই জানা যাবে কোন পার্টনার '
              'কত দিনে টাকা দেয়।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            ...sale.receipts.map((r) => Card(
                  child: ListTile(
                    leading: const Icon(
                        Icons.account_balance_outlined),
                    title: Text(Fmt.taka(r.amount)),
                    subtitle: Text(
                        '${Fmt.date(r.date)}'
                        '${r.bankReference.isNotEmpty ? ' • রেফ: ${r.bankReference}' : ''}'
                        '${r.feeAmount > 0 ? '\nফি/কাটা: ${Fmt.taka(r.feeAmount)}${r.feeReason.isNotEmpty ? ' (${r.feeReason})' : ''}' : ''}'
                        '${r.bankMatched ? '\nব্যাংক স্টেটমেন্টের সঙ্গে মিলেছে' : ''}'
                        '${r.clawback ? '\nক্লব্যাক / ফেরত চাওয়া হয়েছে' : ''}'
                        '${r.note.isNotEmpty ? '\n${r.note}' : ''}'
                        '${r.documentPath.isNotEmpty ? '\nস্লিপ সংযুক্ত আছে: ${r.documentPath.split('/').last}' : ''}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (r.documentPath.isNotEmpty)
                          IconButton(
                            tooltip: 'স্লিপ দেখুন',
                            icon: const Icon(
                                Icons.attach_file_outlined),
                            onPressed: () =>
                                _openDocument(context, r.documentPath),
                          ),
                        IconButton(
                          tooltip: canDelete
                              ? 'রিসিটটি মুছুন'
                              : 'মুছতে অ্যাডমিন বা ম্যানেজার হতে হবে',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: canDelete
                              ? () async {
                                  if (!canCurrentUserDelete(context)) {
                                    showNoPermissionMessage(context);
                                    return;
                                  }
                            // বিক্রি মোছার মতোই রিসিট মোছার আগেও
                            // নিশ্চিতকরণ ডায়ালগ দেখানো হয়।
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: const Text('রিসিটটি মুছে ফেলবেন?'),
                                content: Text(
                                    'এই ${Fmt.taka(r.amount)} টাকার ব্যাংক '
                                    'রিসিট মুছে যাবে — মোট প্রাপ্তি ও '
                                    'বাকি হিসাব আবার আপডেট হবে।'),
                                actions: [
                                  TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('না')),
                                  FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('মুছুন')),
                                ],
                              ),
                            );
                            if (ok == true && context.mounted) {
                              context
                                  .read<TrackerProvider>()
                                  .removeSettlementReceipt(sale.id, r.id);
                            }
                                }
                              : null,
                        ),
                      ],
                    ),
                  ),
                )),
          const SizedBox(height: 20),
          const Text('পার্টনারের তথ্য',
              style:
                  TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: partner.color,
                child: Text(partner.name[0],
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold)),
              ),
              title: Text(partner.nameBn),
              subtitle: Text(
                  '${partner.downPaymentNote}\n${partner.settlementNote}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const PartnersScreen()),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
