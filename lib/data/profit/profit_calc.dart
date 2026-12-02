// লাভ-ক্ষতির হিসাব (P&L) — খাঁটি হিসাবের কোড, কোনো Flutter
// import নেই, তাই টেস্ট/ইউআই — সব জায়গা থেকে ডাকা যায়।
//
// সূত্র (বাংলায়):
//   প্রতি বিক্রির লাভ = বিক্রয়মূল্য − ক্রয়মূল্য − ফাইন্যান্স ফি
//     (EMI হলে; নগদে ফি ০)
//   নিট লাভ/ক্ষতি = সব বিক্রির লাভের যোগফল + অর্জিত ইনসেনটিভ
//     − ক্যাশ বুকের খরচ
//   (ইনসেনটিভ মাস/নিয়মভিত্তিক, প্রতি বিক্রিতে ভাগ করা হয় না
//    — আলাদা লাইনে দেখাতে হবে।)
//
// ক্রয়মূল্য অজানার নিয়ম (খুব গুরুত্বপূর্ণ):
// - cost ≤ ০ মানেই অজানা — কখনো ০ খরচ ধরা হয় না।
// - ক্রয়মূল্য অজানা বিক্রির লাভও অজানা (profit == null) —
//   সেটি কোনো মোটে (saleValue/cost/profit) ধরা হয় না,
//   শুধু unknownCount-এ গোনা হয়, যাতে UI-তে আলাদা দেখানো যায়।
// - ফাইন্যান্স ফি প্রতি বিক্রির লাভের ভেতরেই একবার বাদ যায়
//   (profit = salePrice − cost − feeTotal)। তাই statement-এ
//   ফি আর আলাদা করে বাদ দেওয়া হয় না — দুবার বাদ দিলে
//   হিসাব ভুল হবে। statementForPeriod-এর totalFees
//   প্যারামিটার শুধু তথ্য হিসেবে (দেখানোর জন্য) নেওয়া হয়,
//   নিট হিসাবে সেটি ব্যবহার করা হয় না।
// - ইনসেনটিভ কখনো প্রতি বিক্রিতে ভাগ করা হয় না —
//   statement-এ সেটি আলাদা লাইন (earnedIncentive)।

import '../models/stock.dart';

/// একটি বিক্রির লাভের হিসাব।
class SaleProfit {
  /// বিক্রির রেকর্ডের id (sales.id)।
  final String saleId;
  final String brandId;
  final String model;
  final DateTime saleDate;

  /// বিক্রয়মূল্য — SaleRecord.totalPrice (EMI-তে পুরো দাম =
  /// ডাউন পেমেন্ট + পার্টনারের পাওনা)।
  final double salePrice;

  /// ব্যবহার করা ক্রয়মূল্য — null হলে অজানা।
  final double? costPrice;

  /// এই বিক্রির সব সেটেলমেন্ট রিসিটের ফি-র যোগফল
  /// (EMI-তে; নগদ বিক্রিতে ০)।
  final double feeTotal;

  /// লাভ (ঋণাত্মক হলে ক্ষতি) — ক্রয়মূল্য অজানা হলে null।
  final double? profit;

  /// ক্রয়মূল্য জানা আছে কি না।
  bool get hasKnownCost => costPrice != null && profit != null;

  /// ক্ষতি হয়েছে কি না (জানা লাভ ঋণাত্মক হলে)।
  bool get isLoss => profit != null && profit! < 0;

  const SaleProfit({
    required this.saleId,
    required this.brandId,
    required this.model,
    required this.saleDate,
    required this.salePrice,
    required this.costPrice,
    required this.feeTotal,
    required this.profit,
  });
}

/// একটি বিক্রির লাভ বের করে।
///
/// ক্রয়মূল্যের অগ্রাধিকার:
/// 1. sale.costPrice (> ০ হলে) — বিক্রির সময়ের স্ন্যাপশট/ওভাররাইড।
/// 2. stockCost (> ০ হলে) — যুক্ত স্টক আইটেমের cost
///    (কলার provider.costForSale থেকে দেয়)।
/// 3. দুটোই না থাকলে / ≤ ০ হলে — অজানা (profit null)।
///
/// মডেলের ডিফল্ট cost (ModelCost) এখানে কখনো বসানো হয় না —
/// সেটি শুধু স্টকে তোলার সময় prefill-এর জন্য।
/// নগদ বিক্রিতে feeTotal ০ পাঠাতে হয় (কলার তাই করে)।
SaleProfit profitForSale({
  required SaleRecord sale,
  double? stockCost,
  required double feeTotal,
}) {
  final double? cost = (sale.costPrice != null && sale.costPrice! > 0)
      ? sale.costPrice
      : (stockCost != null && stockCost > 0 ? stockCost : null);
  final double? profit =
      cost == null ? null : sale.totalPrice - cost - feeTotal;
  return SaleProfit(
    saleId: sale.id,
    brandId: sale.brandId,
    model: sale.model,
    saleDate: sale.saleDate,
    salePrice: sale.totalPrice,
    costPrice: cost,
    feeTotal: feeTotal,
    profit: profit,
  );
}

/// একাধিক বিক্রির লাভের সারসংক্ষেপ — সব মোট শুধু
/// ক্রয়মূল্য-জানা বিক্রির ওপরেই ধরা হয়।
class ProfitSummary {
  /// জানা-খরচ বিক্রিগুলোর বিক্রয়মূল্যের যোগফল।
  final double totalSaleValue;

  /// জানা-খরচ বিক্রিগুলোর ক্রয়মূল্যের যোগফল।
  final double totalCost;

  /// ধনাত্মক লাভগুলোর যোগফল (ক্ষতি বাদে)।
  final double totalProfit;

  /// ক্ষতিগুলোর যোগফল — ধনাত্মক সংখ্যা হিসেবে
  /// (যেমন ৩টি ক্ষতি −৫০০, −৩০০ হলে totalLoss = ৮০০)।
  final double totalLoss;

  /// নিট লাভ = totalProfit − totalLoss
  /// (= জানা লাভগুলোর সরাসরি যোগফল)।
  final double netProfit;

  /// জানা-খরচ বিক্রিগুলোর ফি-র যোগফল
  /// (লাভের ভেতরেই বাদ গেছে — আলাদা মোট, শুধু দেখানোর জন্য)।
  final double totalFees;

  /// ক্রয়মূল্য-জানা বিক্রির সংখ্যা।
  final int knownCount;

  /// ক্রয়মূল্য-অজানা বিক্রির সংখ্যা (মোটে ধরা হয়নি)।
  final int unknownCount;

  const ProfitSummary({
    required this.totalSaleValue,
    required this.totalCost,
    required this.totalProfit,
    required this.totalLoss,
    required this.netProfit,
    required this.totalFees,
    required this.knownCount,
    required this.unknownCount,
  });
}

/// [profits]-এর সারসংক্ষেপ — শুধু জানা-খরচ বিক্রি মোটে ধরে।
ProfitSummary summarize(List<SaleProfit> profits) {
  var saleValue = 0.0;
  var cost = 0.0;
  var profitPos = 0.0;
  var loss = 0.0;
  var fees = 0.0;
  var known = 0;
  var unknown = 0;
  for (final p in profits) {
    if (p.profit == null || p.costPrice == null) {
      unknown++;
      continue;
    }
    known++;
    saleValue += p.salePrice;
    cost += p.costPrice!;
    fees += p.feeTotal;
    if (p.profit! >= 0) {
      profitPos += p.profit!;
    } else {
      loss += -p.profit!;
    }
  }
  return ProfitSummary(
    totalSaleValue: saleValue,
    totalCost: cost,
    totalProfit: profitPos,
    totalLoss: loss,
    netProfit: profitPos - loss,
    totalFees: fees,
    knownCount: known,
    unknownCount: unknown,
  );
}

/// মডেল বা ব্র্যান্ড অনুযায়ী লাভের গ্রুপ।
/// ব্র্যান্ড-গ্রুপে [model] null থাকে; মডেল-গ্রুপে
/// [brandId] ও [model] দুটোই থাকে।
class ProfitGroup {
  final String brandId;

  /// মডেল-গ্রুপে মডেলের নাম, ব্র্যান্ড-গ্রুপে null।
  final String? model;

  /// জানা-খরচ বিক্রির সংখ্যা (মোটে ধরা হয়েছে)।
  final int qty;

  /// জানা-খরচ বিক্রির বিক্রয়মূল্যের যোগফল।
  final double saleValue;

  /// জানা-খরচ বিক্রির ক্রয়মূল্যের যোগফল।
  final double cost;

  /// জানা লাভের নিট যোগফল (লাভ − ক্ষতি)।
  final double profit;

  /// মার্জিন % = profit / cost × ১০০ — cost ০ হলে null।
  final double? marginPct;

  /// ক্রয়মূল্য-অজানা বিক্রির সংখ্যা (মোটে ধরা হয়নি)।
  final int unknownCount;

  const ProfitGroup({
    required this.brandId,
    required this.model,
    required this.qty,
    required this.saleValue,
    required this.cost,
    required this.profit,
    required this.marginPct,
    required this.unknownCount,
  });
}

List<ProfitGroup> _groupBy(
  List<SaleProfit> profits,
  String Function(SaleProfit p) keyOf,
  String Function(SaleProfit p) brandOf,
  String? Function(SaleProfit p) modelOf,
) {
  final byKey = <String, List<SaleProfit>>{};
  for (final p in profits) {
    byKey.putIfAbsent(keyOf(p), () => []).add(p);
  }
  final out = <ProfitGroup>[];
  for (final entry in byKey.entries) {
    final list = entry.value;
    var qty = 0;
    var saleValue = 0.0;
    var cost = 0.0;
    var profit = 0.0;
    var unknown = 0;
    for (final p in list) {
      if (p.profit == null || p.costPrice == null) {
        unknown++;
        continue;
      }
      qty++;
      saleValue += p.salePrice;
      cost += p.costPrice!;
      profit += p.profit!;
    }
    final first = list.first;
    out.add(ProfitGroup(
      brandId: brandOf(first),
      model: modelOf(first),
      qty: qty,
      saleValue: saleValue,
      cost: cost,
      profit: profit,
      marginPct: cost > 0 ? profit / cost * 100 : null,
      unknownCount: unknown,
    ));
  }
  // বিক্রয়মূল্য বেশি — আগে (UI-তে বড় গ্রুপ ওপরে)।
  out.sort((a, b) => b.saleValue.compareTo(a.saleValue));
  return out;
}

/// (ব্র্যান্ড, মডেল) অনুযায়ী গ্রুপ — প্রতিটি গ্রুপে
/// qty/saleValue/cost/profit শুধু জানা-খরচ বিক্রির।
List<ProfitGroup> groupByModel(List<SaleProfit> profits) =>
    _groupBy(profits, (p) => '${p.brandId}\u0000${p.model}',
        (p) => p.brandId, (p) => p.model);

/// ব্র্যান্ড অনুযায়ী গ্রুপ — প্রতিটি গ্রুপের [ProfitGroup.model]
/// null থাকে; বাকি মোট মডেল-গ্রুপের মতোই।
List<ProfitGroup> groupByBrand(List<SaleProfit> profits) =>
    _groupBy(profits, (p) => p.brandId, (p) => p.brandId, (_) => null);

/// একটি সময়ের লাভ-ক্ষতির বিবরণী (statement)।
class ProfitStatement {
  /// সব বিক্রির লাভের নিট যোগফল (জানা-খরচ বিক্রি শুধু)।
  final double grossSaleProfit;

  /// অর্জিত ইনসেনটিভ (মাস/নিয়মভিত্তিক — প্রতি বিক্রিতে
  /// ভাগ করা হয় না, আলাদা লাইন)।
  final double earnedIncentive;

  /// ক্যাশ বুকের খরচ (ব্যাংক ডিপোজিট বাদ — খরচ নয়)।
  final double cashExpenses;

  /// ফাইন্যান্স ফি-র মোট — শুধু তথ্য হিসেবে; নিট হিসাবে
  /// এটি বাদ দেওয়া হয় না, কারণ প্রতি বিক্রির লাভের
  /// ভেতরেই ফি একবার বাদ গেছে।
  final double totalFees;

  /// নিট লাভ/ক্ষতি = grossSaleProfit + earnedIncentive
  /// − cashExpenses (ফি দুবার বাদ যায় না)।
  final double netProfit;

  const ProfitStatement({
    required this.grossSaleProfit,
    required this.earnedIncentive,
    required this.cashExpenses,
    required this.totalFees,
    required this.netProfit,
  });
}

/// লাভ-ক্ষতির বিবরণী বানায়।
///
/// নিট = Σ বিক্রির লাভ + অর্জিত ইনসেনটিভ − ক্যাশ বুকের খরচ।
/// [totalFees] শুধু দেখানোর জন্য নেওয়া হয় — ফি ইতিমধ্যে
/// প্রতি বিক্রির লাভে বাদ গেছে, তাই এখানে আর বাদ দেওয়া
/// হয় না (দুবার বাদ দিলে নিট ভুল হবে)।
ProfitStatement statementForPeriod({
  required List<SaleProfit> sales,
  required double earnedIncentive,
  required double cashExpenses,
  required double totalFees,
}) {
  final summary = summarize(sales);
  return ProfitStatement(
    grossSaleProfit: summary.netProfit,
    earnedIncentive: earnedIncentive,
    cashExpenses: cashExpenses,
    totalFees: totalFees,
    netProfit: summary.netProfit + earnedIncentive - cashExpenses,
  );
}
