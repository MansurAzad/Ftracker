import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/stat_card.dart';

/// অ্যানালিটিক্স (P2-7) — শুধু রেকর্ড করা আসল ডেটা থেকে হিসাব;
/// কোনো বানানো সংখ্যা নেই। খালি থাকলে চার্টের বদলে বাংলায়
/// খালি-অবস্থার বার্তা দেখায়।
///
/// সময়কাল: ড্যাশবোর্ডের (dashboard_screen.dart) একই প্যাটার্ন —
/// এই মাস / গত মাস / কাস্টম মাসের পরিসর। কাস্টম পরিসরে
/// ব্র্যান্ড-চার্ট ও টার্গেট-% পরিসরের সব মাসের যোগফল; মাসের
/// ট্রেন্ডে একক মাস বাছাই করলে ওই মাসসহ আগের ৫ মাস (মোট ৬ মাস)
/// দেখানো হয়, যাতে এক মাসের ট্রেন্ড অর্থহীন না হয়।
///
/// উৎস (সব provider-এর আগে থেকে লোড করা ডেটা; নতুন DB টেবিল নেই):
/// - ব্র্যান্ডভিত্তিক বিক্রি (পিস/টাকা), মাসের ট্রেন্ড, সেরা মডেল:
///   provider.salesRecords — নগদ + কিস্তি দুটোই এতে থাকে
///   (AddSaleScreen একই বিক্রির SaleRecord ও InstallmentSale
///   দুটোই বানায়), তাই কিস্তি-বিক্রি আলাদা করে যোগ করা হয় না —
///   নইলে একই বিক্রি দুবার গোনা হতো।
/// - টার্গেট-%: provider.targetFor(brandId, month) — অর্জন ধরা
///   হয় ওই সময়কালের রেকর্ড করা বিক্রি থেকে (recalcAchieved-
///   ForMonth-ও একই SaleRecord উৎস ব্যবহার করে)।
/// - পার্টনারভিত্তিক বাকি: ওই সময়কালের provider.installmentSales
///   থেকে পাওনা - প্রাপ্তি। provider-এর receivableForPartner /
///   receivedForPartner / outstandingForPartner গেটারগুলো সব
///   সময়ের মোট দেয়, তাই সময়কাল-ফিল্টার করা হিসাবে এখানে
///   ফিল্টার করা তালিকা থেকে সরাসরি যোগ করা হয়েছে।
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _S();
}

class _S extends State<AnalyticsScreen> {
  /// 0 = এই মাস, 1 = গত মাস, 2 = কাস্টম পরিসর।
  int _periodMode = 0;

  /// কাস্টম পরিসরের শুরুর ও শেষের মাস ('yyyy-MM')।
  String? _rangeStartMonth;
  String? _rangeEndMonth;

  @override
  void initState() {
    super.initState();
    final current = TrackerProvider.currentMonth();
    _rangeStartMonth = TrackerProvider.addMonths(current, -1);
    _rangeEndMonth = current;
  }

  /// পরিসরের ভেতরের মাসগুলো ('yyyy-MM', পুরোনো → নতুন)।
  List<String> _monthsInRange(String start, String end) {
    final months = <String>[start];
    var m = start;
    while (m != end && months.length < 60) {
      m = TrackerProvider.addMonths(m, 1);
      months.add(m);
    }
    return months;
  }

  /// [endMonth] মাসসহ আগের ৬ মাস (পুরোনো → নতুন)।
  List<String> _lastSixMonths(String endMonth) {
    final months = <String>[];
    var m = TrackerProvider.addMonths(endMonth, -5);
    for (var i = 0; i < 6; i++) {
      months.add(m);
      m = TrackerProvider.addMonths(m, 1);
    }
    return months;
  }

  void _setPeriodMode(int mode, TrackerProvider p) {
    setState(() => _periodMode = mode);
    if (mode == 0) {
      p.selectMonth(TrackerProvider.currentMonth());
    } else if (mode == 1) {
      p.selectMonth(
          TrackerProvider.addMonths(TrackerProvider.currentMonth(), -1));
    }
    // কাস্টম পরিসরে provider-এর নির্বাচিত মাস বদলানো হয় না —
    // নিচের হিসাব পরিসরের মাসগুলো যোগ করে বের করা হয়।
  }

  static const _bnMonthsShort = [
    'জানু', 'ফেব্রু', 'মার্চ', 'এপ্রি', 'মে', 'জুন',
    'জুলাই', 'আগস্ট', 'সেপ্টে', 'অক্টো', 'নভে', 'ডিসে',
  ];

  /// '2026-12' → 'ডিসে ২৬' (চার্টের অক্ষের জন্য ছোট লেবেল)।
  String _shortMonthLabel(String month) {
    final parts = month.split('-');
    if (parts.length != 2) return month;
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[0]);
    if (m == null || y == null || m < 1 || m > 12) return month;
    return '${_bnMonthsShort[m - 1]} ${y % 100}';
  }

  String _monthOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  double _chartMax(Iterable<double> values) {
    var m = values.fold<double>(0, (a, b) => a > b ? a : b);
    if (m < 1) m = 1;
    return m * 1.2;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;
    final isCustom = _periodMode == 2;

    // ---- সময়কালের মাসগুলো ও লেবেল ----
    late final List<String> periodMonths;
    late final String periodLabel;
    if (!isCustom) {
      periodMonths = [month];
      periodLabel = TrackerProvider.monthLabel(month);
    } else {
      final start = _rangeStartMonth ?? month;
      final end = _rangeEndMonth ?? month;
      periodMonths = _monthsInRange(start, end);
      periodLabel =
          '${TrackerProvider.monthLabel(start)} – ${TrackerProvider.monthLabel(end)}';
    }

    // ---- সময়কালের বিক্রি ও কিস্তি-বিক্রি ----
    final periodSales = p.salesRecords
        .where((s) => periodMonths.contains(s.month))
        .toList();
    final periodEmi = p.installmentSales
        .where((s) => periodMonths.contains(_monthOf(s.saleDate)))
        .toList();

    // ---- ব্র্যান্ডভিত্তিক বিক্রি (পিস ও টাকা) ----
    final brandQty = <String, int>{};
    final brandAmount = <String, double>{};
    for (final s in periodSales) {
      brandQty[s.brandId] = (brandQty[s.brandId] ?? 0) + 1;
      brandAmount[s.brandId] =
          (brandAmount[s.brandId] ?? 0) + s.totalPrice;
    }

    // ---- টার্গেট অর্জন % (পরিসরের যোগফল) ----
    final periodTargets = kBrands.map((b) {
      var tq = 0;
      var ta = 0.0;
      for (final m in periodMonths) {
        final t = p.targetFor(b.id, m);
        if (t == null) continue;
        tq += t.targetQty;
        ta += t.targetAmount;
      }
      return BrandTarget(
        brandId: b.id,
        month: periodMonths.length == 1
            ? periodMonths.first
            : '${periodMonths.first} – ${periodMonths.last}',
        targetQty: tq,
        targetAmount: ta,
        achievedQty: brandQty[b.id] ?? 0,
        achievedAmount: brandAmount[b.id] ?? 0,
      );
    }).toList();

    // ---- মাসের ট্রেন্ড (কাস্টম: পরিসরের মাস; একক মাস: শেষ ৬ মাস) ----
    final trendMonths =
        isCustom ? periodMonths : _lastSixMonths(month);
    final trendQty = <String, int>{};
    final trendAmount = <String, double>{};
    for (final s in p.salesRecords) {
      if (!trendMonths.contains(s.month)) continue;
      trendQty[s.month] = (trendQty[s.month] ?? 0) + 1;
      trendAmount[s.month] =
          (trendAmount[s.month] ?? 0) + s.totalPrice;
    }

    // ---- সেরা মডেল (পরিমাণ অনুযায়ী, সেরা ১০) ----
    final modelQty = <String, int>{};
    final modelAmount = <String, double>{};
    for (final s in periodSales) {
      final key =
          s.model.trim().isEmpty ? 'মডেল লেখা হয়নি' : s.model.trim();
      modelQty[key] = (modelQty[key] ?? 0) + 1;
      modelAmount[key] = (modelAmount[key] ?? 0) + s.totalPrice;
    }
    final topModels = modelQty.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top10 = topModels.take(10).toList();
    final topModelQty = top10.isEmpty ? 1 : top10.first.value;

    // ---- পার্টনারভিত্তিক সেটেলমেন্ট বাকি (পাওনা - প্রাপ্তি) ----
    final partnerIds = periodEmi.map((e) => e.partnerId).toSet().toList();
    final partnerRows = partnerIds.map((id) {
      final sales = periodEmi.where((e) => e.partnerId == id).toList();
      final first = sales.first;
      return _PartnerRow(
        partnerId: id,
        name: partnerNameFor(id, first.customPartnerName),
        count: sales.length,
        due: sales.fold<double>(0, (s, e) => s + e.partnerDue),
        received:
            sales.fold<double>(0, (s, e) => s + e.partnerReceived),
        outstanding:
            sales.fold<double>(0, (s, e) => s + e.partnerOutstanding),
        downPayment:
            sales.fold<double>(0, (s, e) => s + e.downPayment),
      );
    }).toList()
      ..sort((a, b) => b.outstanding.compareTo(a.outstanding));

    final totalSales = periodSales.length;
    final totalAmount =
        periodSales.fold<double>(0, (s, e) => s + e.totalPrice);
    final totalDown =
        periodEmi.fold<double>(0, (s, e) => s + e.downPayment);
    final totalOutstanding =
        periodEmi.fold<double>(0, (s, e) => s + e.partnerOutstanding);

    final maxQty = _chartMax(
        kBrands.map((b) => (brandQty[b.id] ?? 0).toDouble()));
    final maxAmount =
        _chartMax(kBrands.map((b) => brandAmount[b.id] ?? 0));
    final maxTrend = _chartMax(
        trendMonths.map((m) => trendAmount[m] ?? 0));

    return Scaffold(
      appBar: AppBar(title: const Text('অ্যানালিটিক্স')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
          // ---- সময়কাল নির্বাচন (ড্যাশবোর্ডের প্যাটার্ন) ----
          SegmentedButton<int>(
            segments: const [
              ButtonSegment<int>(
                  value: 0,
                  label: Text('এই মাস'),
                  icon: Icon(Icons.calendar_month_outlined)),
              ButtonSegment<int>(
                  value: 1,
                  label: Text('গত মাস'),
                  icon: Icon(Icons.history_outlined)),
              ButtonSegment<int>(
                  value: 2,
                  label: Text('কাস্টম পরিসর'),
                  icon: Icon(Icons.date_range_outlined)),
            ],
            selected: {_periodMode},
            onSelectionChanged: (s) => _setPeriodMode(s.first, p),
          ),
          const SizedBox(height: 12),
          if (isCustom)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: months.contains(_rangeStartMonth)
                            ? _rangeStartMonth
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'শুরুর মাস',
                          border: OutlineInputBorder(),
                        ),
                        items: months
                            .map((m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                      TrackerProvider.monthLabel(m)),
                                ))
                            .toList(),
                        onChanged: (m) {
                          if (m == null) return;
                          setState(() {
                            _rangeStartMonth = m;
                            if (_rangeEndMonth != null &&
                                _rangeEndMonth!.compareTo(m) < 0) {
                              _rangeEndMonth = m;
                            }
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: months.contains(_rangeEndMonth)
                            ? _rangeEndMonth
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'শেষের মাস',
                          border: OutlineInputBorder(),
                        ),
                        items: months
                            .map((m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                      TrackerProvider.monthLabel(m)),
                                ))
                            .toList(),
                        onChanged: (m) {
                          if (m == null) return;
                          setState(() {
                            _rangeEndMonth = m;
                            if (_rangeStartMonth != null &&
                                _rangeStartMonth!.compareTo(m) > 0) {
                              _rangeStartMonth = m;
                            }
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (isCustom) const SizedBox(height: 12),
          if (!isCustom)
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
          if (!isCustom) const SizedBox(height: 12),
          Text(
            '$periodLabel-এর হিসাব',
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
                  title: 'মোট বিক্রি',
                  value: '$totalSales টি',
                  icon: Icons.point_of_sale_outlined,
                  color: AppColors.primary),
              StatCard(
                  title: 'মোট বিক্রির টাকা',
                  value: Fmt.taka(totalAmount),
                  icon: Icons.payments_outlined,
                  color: AppColors.success),
              StatCard(
                  title: 'ডাউন পেমেন্ট পাওয়া',
                  value: Fmt.taka(totalDown),
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.info),
              StatCard(
                  title: 'পার্টনারের কাছে বাকি',
                  value: Fmt.taka(totalOutstanding),
                  icon: Icons.pending_actions_outlined,
                  color: AppColors.warning),
            ],
          ),
          const SizedBox(height: 20),
          if (periodSales.isEmpty) ...[
            const SizedBox(
              height: 260,
              child: EmptyState(
                title: 'এই সময়কালে কোনো বিক্রি রেকর্ড হয়নি',
                subtitle: 'বিক্রি যোগ করলে এখানে ব্র্যান্ডভিত্তিক চার্ট, '
                    'মাসের ট্রেন্ড ও সেরা মডেলের তালিকা দেখাবে।',
                icon: Icons.bar_chart_outlined,
              ),
            ),
          ] else ...[
            Text('ব্র্যান্ডভিত্তিক বিক্রি (পিস) — $periodLabel',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: BarChart(
                BarChartData(
                  maxY: maxQty,
                  barGroups: List.generate(kBrands.length, (i) {
                    return BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                          toY: (brandQty[kBrands[i].id] ?? 0).toDouble(),
                          color: kBrands[i].color,
                          width: 18),
                    ]);
                  }),
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(kBrands[v.toInt()].name,
                              style: const TextStyle(fontSize: 9)),
                        ),
                      ),
                    ),
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('ব্র্যান্ডভিত্তিক বিক্রি (টাকা) — $periodLabel',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: BarChart(
                BarChartData(
                  maxY: maxAmount,
                  barGroups: List.generate(kBrands.length, (i) {
                    return BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                          toY: brandAmount[kBrands[i].id] ?? 0,
                          color: kBrands[i].color,
                          width: 18),
                    ]);
                  }),
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(kBrands[v.toInt()].name,
                              style: const TextStyle(fontSize: 9)),
                        ),
                      ),
                    ),
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'প্রতিটি ব্র্যান্ডের নিচে পিস ও টাকার চার্টে শুধু '
              'এই সময়কালের রেকর্ড করা বিক্রিই গোনা হয়েছে।',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            Text(
                isCustom
                    ? 'মাসের ট্রেন্ড (টাকা) — $periodLabel'
                    : 'মাসের ট্রেন্ড (টাকা) — শেষ ৬ মাস',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxTrend,
                  lineBarsData: [
                    LineChartBarData(
                      spots: List.generate(
                        trendMonths.length,
                        (i) => FlSpot(
                            i.toDouble(), trendAmount[trendMonths[i]] ?? 0),
                      ),
                      isCurved: true,
                      color: AppColors.primary,
                      barWidth: 3,
                      dotData: const FlDotData(show: true),
                      belowBarData: BarAreaData(
                        show: true,
                        color:
                            AppColors.primary.withValues(alpha: 0.15),
                      ),
                    ),
                  ],
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= trendMonths.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(_shortMonthLabel(trendMonths[i]),
                                style: const TextStyle(fontSize: 9)),
                          );
                        },
                      ),
                    ),
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  gridData: const FlGridData(show: true),
                  borderData: FlBorderData(show: false),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ...trendMonths.map((m) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(TrackerProvider.monthLabel(m),
                          style: const TextStyle(
                              color: AppColors.textSecondary)),
                      Text(
                          '${trendQty[m] ?? 0} টি • ${Fmt.taka(trendAmount[m] ?? 0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                )),
            const SizedBox(height: 20),
            const Text('সেরা মডেল (পরিমাণ অনুযায়ী, সেরা ১০)',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...top10.asMap().entries.map((e) {
              final rank = e.key + 1;
              final model = e.value.key;
              final qty = e.value.value;
              final amount = modelAmount[model] ?? 0;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text('$rank. $model',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ),
                          Text('$qty টি • ${Fmt.taka(amount)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: (qty / topModelQty).clamp(0, 1),
                        backgroundColor: AppColors.border,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 20),
          Text('টার্গেট অর্জন % (পিস) — $periodLabel',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...periodTargets.map((t) {
            final brand = kBrands.firstWhere(
              (b) => b.id == t.brandId,
              orElse: () => kBrands.first,
            );
            final hasTarget = t.targetQty > 0;
            final pct = hasTarget
                ? (t.achievedQty / t.targetQty * 100)
                : null;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(brand.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700)),
                        Text(
                          hasTarget
                              ? '${pct!.toStringAsFixed(1)}% '
                                  '(${t.achievedQty}/${t.targetQty} পিস)'
                              : 'টার্গেট বসানো হয়নি '
                                  '(${t.achievedQty} পিস বিক্রি)',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: hasTarget
                          ? (t.achievedQty / t.targetQty).clamp(0, 1)
                          : 0,
                      backgroundColor: AppColors.border,
                      color: brand.color,
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          Text('পার্টনারভিত্তিক সেটেলমেন্ট বাকি — $periodLabel',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text(
            'পাওনা − ব্যাংকে এসেছে = বাকি। ডাউন পেমেন্ট আলাদা '
            'হিসাব — ক্রেতা দোকানকে সঙ্গে সঙ্গে দেয়, কোম্পানির '
            'ব্যাংক জমার সঙ্গে মেশানো হয় না।',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          if (periodEmi.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'এই সময়কালে কোনো কিস্তি বিক্রি রেকর্ড হয়নি — '
                  'তাই কোনো পার্টনারের সেটেলমেন্ট বাকিও নেই।',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            ...partnerRows.map((r) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15)),
                        const SizedBox(height: 4),
                        Text(
                            '${r.count} টি বিক্রি • পাওনা ${Fmt.taka(r.due)}'
                            ' • ব্যাংকে এসেছে ${Fmt.taka(r.received)}'),
                        Text('এখনো বাকি: ${Fmt.taka(r.outstanding)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800)),
                        Text(
                            'আলাদা হিসাব — ডাউন পেমেন্ট পাওয়া: '
                            '${Fmt.taka(r.downPayment)}',
                            style: const TextStyle(
                                color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                )),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _PartnerRow {
  final String partnerId;
  final String name;
  final int count;
  final double due;
  final double received;
  final double outstanding;
  final double downPayment;
  const _PartnerRow({
    required this.partnerId,
    required this.name,
    required this.count,
    required this.due,
    required this.received,
    required this.outstanding,
    required this.downPayment,
  });
}
