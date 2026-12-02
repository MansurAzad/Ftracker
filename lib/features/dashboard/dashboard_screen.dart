import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../data/models/incentive.dart';
import '../../data/profit/profit_calc.dart' as profit_calc;
import '../../data/providers/tracker_provider.dart';
import '../../core/utils/formatters.dart';
import '../../core/constants/brands.dart';
import '../../widgets/stat_card.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/brand_card.dart';
import '../settings/settings_screen.dart';
import '../brands/brand_detail_screen.dart';
import '../profit_loss/profit_loss_screen.dart';

/// ড্যাশবোর্ড — মাসের হিসাব, কিস্তি সেটেলমেন্ট, ব্র্যান্ড
/// অনুযায়ী অগ্রগতি। উপরে সময়কাল বাছাই করা যায়: এই মাস,
/// গত মাস, বা কাস্টম মাসের পরিসর। নিচে টার্গেট বনাম
/// অর্জনের চার্ট আছে — পিস ও টাকা, দুটোই।
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _S();
}

class _S extends State<DashboardScreen> {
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

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;
    final isCustom = _periodMode == 2;

    // ---- এই সময়কালের ব্র্যান্ডভিত্তিক টার্গেট ----
    // মাসিক: নির্বাচিত মাসের সারি। কাস্টম: পরিসরের সব মাসের যোগফল।
    List<BrandTarget> periodTargets;
    double earned;
    int periodTargetQty, periodAchievedQty;
    String periodLabel;
    if (!isCustom) {
      periodTargets = kBrands
          .map((b) =>
              p.targetFor(b.id, month) ??
              BrandTarget(brandId: b.id, month: month))
          .toList();
      earned = p.totalIncentiveEarned;
      periodTargetQty = p.totalTargetQty;
      periodAchievedQty = p.totalAchievedQty;
      periodLabel = TrackerProvider.monthLabel(month);
    } else {
      final start = _rangeStartMonth ?? month;
      final end = _rangeEndMonth ?? month;
      final rangeMonths = _monthsInRange(start, end);
      periodTargets = kBrands.map((b) {
        var tq = 0, aq = 0;
        var ta = 0.0, aa = 0.0;
        for (final m in rangeMonths) {
          final t = p.targetFor(b.id, m);
          if (t == null) continue;
          tq += t.targetQty;
          aq += t.achievedQty;
          ta += t.targetAmount;
          aa += t.achievedAmount;
        }
        return BrandTarget(
          brandId: b.id,
          month: rangeMonths.length == 1
              ? rangeMonths.first
              : '${rangeMonths.first} – ${rangeMonths.last}',
          targetQty: tq,
          achievedQty: aq,
          targetAmount: ta,
          achievedAmount: aa,
        );
      }).toList();
      periodTargetQty =
          periodTargets.fold(0, (s, t) => s + t.targetQty);
      periodAchievedQty =
          periodTargets.fold(0, (s, t) => s + t.achievedQty);
      earned = 0;
      for (final m in rangeMonths) {
        earned += p.earnedIncentiveForMonth(m);
      }
      periodLabel =
          '${TrackerProvider.monthLabel(start)} – ${TrackerProvider.monthLabel(end)}';
    }

    double chartMax(Iterable<double> values) {
      var m = values.fold<double>(0, (a, b) => a > b ? a : b);
      if (m < 1) m = 1;
      return m * 1.2;
    }

    final maxQty = chartMax(periodTargets
        .expand((t) => [t.targetQty.toDouble(), t.achievedQty.toDouble()]));
    final maxAmount = chartMax(periodTargets
        .expand((t) => [t.targetAmount, t.achievedAmount]));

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
          // ---- সময়কাল নির্বাচন ----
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
          // ---- কাস্টম পরিসরের মাস বাছাই ----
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
                  title: 'মোট টার্গেট (পিস)',
                  value: Fmt.qty(periodTargetQty),
                  icon: Icons.flag_outlined,
                  color: AppColors.primary),
              StatCard(
                  title: 'মোট অর্জন (পিস)',
                  value: Fmt.qty(periodAchievedQty),
                  icon: Icons.check_circle_outline,
                  color: AppColors.success),
              StatCard(
                  // হিসাব-করা অর্জিত ইনসেনটিভ (নিয়ম × অর্জন) —
                  // ক্লেইমের যোগফল নয়।
                  title: 'অর্জিত ইনসেনটিভ (হিসাব করা)',
                  value: Fmt.taka(earned),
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
          // ---- লাভ-ক্ষতি — চলতি মাসের সারসংক্ষেপ ----
          // profitStatementForMonth(চলতি মাস) — ড্যাশবোর্ডের
          // নির্বাচিত সময়কালের সঙ্গে এর সম্পর্ক নেই; এটি
          // সবসময় চলতি মাসের হিসাব দেখায়। ট্যাপ করলে
          // লাভ-ক্ষতির পূর্ণ স্ক্রিন খোলে।
          Builder(builder: (context) {
            final now = DateTime.now();
            final plMonth = TrackerProvider.currentMonth();
            final plStatement = p.profitStatementForMonth(plMonth);
            final plProfits = p.profitsForPeriod(
              from: DateTime(now.year, now.month, 1),
              to: DateTime(now.year, now.month + 1, 0),
            );
            final plUnknown =
                profit_calc.summarize(plProfits).unknownCount;
            final plIsLoss = plStatement.netProfit < 0;
            final plColor =
                plIsLoss ? AppColors.danger : AppColors.success;
            final plSoft = plIsLoss
                ? AppColors.dangerSoft
                : AppColors.successSoft;
            return Card(
              color: plSoft,
              child: ListTile(
                leading: Icon(
                    plIsLoss
                        ? Icons.trending_down_outlined
                        : Icons.trending_up_outlined,
                    color: plColor,
                    size: 28),
                title: Text(
                    'লাভ-ক্ষতি — ${TrackerProvider.monthLabel(plMonth)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  'খরচের পর নিট: ${plIsLoss ? 'ক্ষতি ${Fmt.taka(-plStatement.netProfit)}' : Fmt.taka(plStatement.netProfit)}'
                  ' • বিক্রির লাভ ${Fmt.taka(plStatement.grossSaleProfit)}'
                  ' • ইনসেনটিভ ${Fmt.taka(plStatement.earnedIncentive)}'
                  ' • খরচ ${Fmt.taka(plStatement.cashExpenses)}'
                  '${plUnknown > 0 ? '\n$plUnknown টি বিক্রির ক্রয়মূল্য অজানা — নিটে ধরা হয়নি' : ''}',
                ),
                trailing: const Icon(Icons.chevron_right,
                    color: AppColors.textSecondary),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ProfitLossScreen()),
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          Text('টার্গেট বনাম অর্জন (পিস) — $periodLabel',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          SizedBox(
            height: 240,
            child: BarChart(
              BarChartData(
                maxY: maxQty,
                barGroups: List.generate(kBrands.length, (i) {
                  final t = periodTargets[i];
                  return BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                        toY: t.targetQty.toDouble(),
                        color: AppColors.border,
                        width: 10),
                    BarChartRodData(
                        toY: t.achievedQty.toDouble(),
                        color: kBrands[i].color,
                        width: 10),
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
          const Text('ধূসর = টার্গেট, রঙিন = অর্জন',
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 20),
          Text('টার্গেট বনাম অর্জন (টাকা) — $periodLabel',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          SizedBox(
            height: 240,
            child: BarChart(
              BarChartData(
                maxY: maxAmount,
                barGroups: List.generate(kBrands.length, (i) {
                  final t = periodTargets[i];
                  return BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                        toY: t.targetAmount,
                        color: AppColors.border,
                        width: 10),
                    BarChartRodData(
                        toY: t.achievedAmount,
                        color: kBrands[i].color,
                        width: 10),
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
          const Text('ধূসর = টার্গেট টাকা, রঙিন = অর্জিত টাকা',
              style: TextStyle(color: AppColors.textSecondary)),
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
