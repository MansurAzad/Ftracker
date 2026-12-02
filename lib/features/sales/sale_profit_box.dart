// শেয়ার্ড লাভের বাক্স ও ক্রয়মূল্য এডিট ডায়ালগ — নগদ বিক্রির
// বিস্তারিত (sales_screen) ও কিস্তি-বিক্রির বিস্তারিত
// (installment_detail_screen) — দুই জায়গাতেই একই হিসাব
// দেখায়, যাতে দুই স্ক্রিনে লাভের সংখ্যা কখনো না মেলে।
//
// সূত্র (profit_calc.dart): লাভ = বিক্রয়মূল্য − ক্রয়মূল্য
// − ফাইন্যান্স ফি (EMI হলে; নগদে ০)। ফি লাভের ভেতরেই
// একবার বাদ যায় — এখানে আর আলাদা করে বাদ দেওয়া হয় না।
// বিক্রয়মূল্য সবসময় পুরো দাম (EMI-তে ডাউন পেমেন্ট +
// পার্টনারের পাওনা), শুধু ডাউন পেমেন্ট নয়।
// ক্রয়মূল্য অজানা হলে লাভও অজানা দেখায়, কখনো ৳০ নয়।
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';

/// সংখ্যা টেক্সট ফিল্ডে বসানোর মতো করে লেখে — পূর্ণসংখ্যা
/// হলে দশমিক ছাড়া, কমা ছাড়া (parseAmount কমা পড়তে
/// পারে না, তাই Fmt.qty এখানে ব্যবহার করা হয় না)।
String _plainNumber(double v) =>
    v.truncateToDouble() == v ? v.toInt().toString() : v.toString();

/// একটি বিক্রির লাভের হিসাবের বাক্স (বাংলায়)।
///
/// [sale] যে বিক্রি, তার provider.profitForSale দিয়ে হিসাব
/// দেখায়। [editable] মিথ্যা হলে "ক্রয়মূল্য বসান/বদলান"
/// বোতাম দেখায় না — কিস্তি তালিকা থেকে যোগ করা পুরোনো
/// কিস্তি-বিক্রির সঙ্গে বিক্রির তালিকার রেকর্ড যুক্ত না
/// থাকলে ক্রয়মূল্য রাখার জায়গা নেই, তাই সেখানে শুধু
/// হিসাব দেখায় আর কারণ লিখে দেয়।
class SaleProfitBox extends StatelessWidget {
  final SaleRecord sale;
  final bool editable;

  const SaleProfitBox({
    super.key,
    required this.sale,
    this.editable = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final profit = p.profitForSale(sale);
    final isEmi = sale.saleType == SaleType.emi;

    Widget row(String label, String value,
        {bool bold = false, Color? valueColor}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,
                  style: const TextStyle(color: AppColors.textSecondary)),
              Flexible(
                child: Text(value,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontWeight:
                            bold ? FontWeight.w800 : FontWeight.w600,
                        color: valueColor)),
              ),
            ],
          ),
        );

    final String profitText;
    final Color? profitColor;
    if (profit.profit == null) {
      profitText = 'অজানা — ক্রয়মূল্য দিন';
      profitColor = AppColors.textSecondary;
    } else if (profit.isLoss) {
      profitText = 'ক্ষতি ${Fmt.taka(-profit.profit!)}';
      profitColor = AppColors.danger;
    } else {
      profitText = 'লাভ ${Fmt.taka(profit.profit!)}';
      profitColor = AppColors.success;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('লাভের হিসাব',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          row('বিক্রয়মূল্য', Fmt.taka(profit.salePrice)),
          row(
              'ক্রয়মূল্য',
              profit.costPrice != null
                  ? Fmt.taka(profit.costPrice!)
                  : 'অজানা'),
          row('ফাইন্যান্স ফি${isEmi ? ' (EMI)' : ' (নগদ)'}',
              Fmt.taka(profit.feeTotal)),
          row('লাভ/ক্ষতি', profitText,
              bold: true, valueColor: profitColor),
          if (editable) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => showEditSaleCostDialog(context, sale),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(profit.costPrice != null
                    ? 'ক্রয়মূল্য বদলান'
                    : 'ক্রয়মূল্য বসান'),
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            const Text(
              'এই কিস্তি-বিক্রির সঙ্গে বিক্রির তালিকার রেকর্ড '
              'যুক্ত নেই, তাই ক্রয়মূল্য এখানে বসানো যাবে না।',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// বিক্রির ক্রয়মূল্য বসানো/বদলানোর ডায়ালগ।
///
/// এখনকার জানা ক্রয়মূল্য (বিক্রির নিজের costPrice, না
/// থাকলে যুক্ত স্টকের cost) ঘরে বসানো থাকে; অজানা হলে ঘর
/// খালি থাকে। "মুছে ফেলুন (অজানা করুন)" চাপলে
/// updateSaleCostPrice-এ null যায় — লাভ আবার অজানা হয়।
/// খালি বা ভুল লেখা কখনো চুপচাপ ০ ধরে সেভ হয় না।
Future<void> showEditSaleCostDialog(
    BuildContext context, SaleRecord sale) async {
  final p = context.read<TrackerProvider>();
  final current = p.costForSale(sale);
  final controller = TextEditingController(
      text: current != null ? _plainNumber(current) : '');
  String? error;
  await showDialog<void>(
    context: context,
    builder: (dCtx) => StatefulBuilder(
      builder: (dCtx, setDialogState) => AlertDialog(
        title: const Text('ক্রয়মূল্য বসান/বদলান'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${sale.model} • বিক্রয়মূল্য ${Fmt.taka(sale.totalPrice)}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'ক্রয়মূল্য (৳)',
                border: const OutlineInputBorder(),
                errorText: error,
              ),
            ),
            if (current == null) ...[
              const SizedBox(height: 8),
              const Text(
                'এখনো ক্রয়মূল্য দেওয়া হয়নি — তাই এই বিক্রির '
                'লাভ অজানা দেখাচ্ছে।',
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          if (current != null)
            TextButton(
              onPressed: () async {
                await p.updateSaleCostPrice(sale.id, null);
                if (dCtx.mounted) Navigator.pop(dCtx);
              },
              child: const Text('মুছে ফেলুন (অজানা করুন)'),
            ),
          TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('বাতিল')),
          FilledButton(
            onPressed: () async {
              final err = requirePositiveAmount(controller.text,
                  emptyMessage: 'ক্রয়মূল্য লিখুন',
                  invalidMessage: 'ক্রয়মূল্যে শুধু সংখ্যা লিখুন',
                  nonPositiveMessage: 'ক্রয়মূল্য ০-এর বেশি হতে হবে');
              if (err != null) {
                setDialogState(() => error = err);
                return;
              }
              await p.updateSaleCostPrice(
                  sale.id, parseAmount(controller.text));
              if (dCtx.mounted) Navigator.pop(dCtx);
            },
            child: const Text('সংরক্ষণ করুন'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
}

/// স্টক আইটেমের ক্রয়মূল্য বসানো/বদলানোর ডায়ালগ।
///
/// জানা থাকলে এখনকার দাম ঘরে বসানো থাকে, অজানা
/// (cost ≤ ০) হলে ঘর খালি থাকে। "মুছে ফেলুন (অজানা করুন)"
/// চাপলে updateStockCost-এ ০ যায় — ০ মানেই অজানা।
Future<void> showEditStockCostDialog(
    BuildContext context, StockItem item) async {
  final p = context.read<TrackerProvider>();
  final current = item.cost > 0 ? item.cost : null;
  final controller = TextEditingController(
      text: current != null ? _plainNumber(current) : '');
  String? error;
  await showDialog<void>(
    context: context,
    builder: (dCtx) => StatefulBuilder(
      builder: (dCtx, setDialogState) => AlertDialog(
        title: const Text('ক্রয়মূল্য বসান/বদলান'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${item.model} • IMEI: ${item.imei}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'ক্রয়মূল্য (৳)',
                border: const OutlineInputBorder(),
                errorText: error,
              ),
            ),
            if (current == null) ...[
              const SizedBox(height: 8),
              const Text(
                'এখনো ক্রয়মূল্য দেওয়া হয়নি — স্টক তালিকায় '
                '"অজানা" দেখাচ্ছে।',
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          if (current != null)
            TextButton(
              onPressed: () async {
                await p.updateStockCost(item.id, 0);
                if (dCtx.mounted) Navigator.pop(dCtx);
              },
              child: const Text('মুছে ফেলুন (অজানা করুন)'),
            ),
          TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('বাতিল')),
          FilledButton(
            onPressed: () async {
              final err = requirePositiveAmount(controller.text,
                  emptyMessage: 'ক্রয়মূল্য লিখুন',
                  invalidMessage: 'ক্রয়মূল্যে শুধু সংখ্যা লিখুন',
                  nonPositiveMessage: 'ক্রয়মূল্য ০-এর বেশি হতে হবে');
              if (err != null) {
                setDialogState(() => error = err);
                return;
              }
              await p.updateStockCost(
                  item.id, parseAmount(controller.text)!);
              if (dCtx.mounted) Navigator.pop(dCtx);
            },
            child: const Text('সংরক্ষণ করুন'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
}
