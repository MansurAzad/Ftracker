import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;
    // নির্বাচিত মাসের টার্গেট — ব্র্যান্ডের ক্রমে, নিরাপদ লুকআপ
    // (পুরোনো p.targets[i] ইনডেক্স-নির্ভর ছিল)।
    final monthTargets = kBrands
        .map((b) =>
            p.targetFor(b.id, month) ?? BrandTarget(brandId: b.id, month: month))
        .toList();
    // অর্জন টার্গেটের বেশি হলেও বার কাটা যাবে না: সর্বোচ্চ
    // মানের ওপর ভিত্তি করে maxY, কমপক্ষে ১।
    double chartMax(Iterable<double> values) {
      var m = values.fold<double>(0, (a, b) => a > b ? a : b);
      if (m < 1) m = 1;
      return m * 1.2;
    }

    final maxQty = chartMax(monthTargets
        .expand((t) => [t.targetQty.toDouble(), t.achievedQty.toDouble()]));
    final maxAmount = chartMax(monthTargets
        .expand((t) => [t.targetAmount, t.achievedAmount]));

    // পার্টনার অনুযায়ী কিস্তির হিসাব (শুধু যাদের বিক্রি আছে)।
    final partnerIds = p.installmentSales
        .map((e) => e.partnerId)
        .toSet()
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('রিপোর্ট')),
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
          const SizedBox(height: 16),
          Text(
              'ব্র্যান্ড অনুযায়ী টার্গেট বনাম অর্জন (পিস) — '
              '${TrackerProvider.monthLabel(month)}',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          SizedBox(
            height: 260,
            child: BarChart(
              BarChartData(
                maxY: maxQty,
                barGroups: List.generate(kBrands.length, (i) {
                  final t = monthTargets[i];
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
          const SizedBox(height: 12),
          const Text('ধূসর = টার্গেট, রঙিন = অর্জন',
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 28),
          Text(
              'ব্র্যান্ড অনুযায়ী টার্গেট বনাম অর্জন (টাকা) — '
              '${TrackerProvider.monthLabel(month)}',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          SizedBox(
            height: 260,
            child: BarChart(
              BarChartData(
                maxY: maxAmount,
                barGroups: List.generate(kBrands.length, (i) {
                  final t = monthTargets[i];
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
          const SizedBox(height: 12),
          const Text('ধূসর = টার্গেট টাকা, রঙিন = অর্জিত টাকা',
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 28),
          const Text('কিস্তি বিক্রি — পার্টনার সেটেলমেন্ট রিপোর্ট',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (p.installmentSales.isEmpty)
            const Text(
              'এখনো কোনো কিস্তি বিক্রি যোগ হয়নি। কিস্তি ট্যাব '
              'থেকে বিক্রি যোগ করলে পার্টনার অনুযায়ী পাওনা, '
              'ব্যাংকে প্রাপ্ত ও বাকি টাকার রিপোর্ট এখানে আসবে।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else ...[
            _line('মোট কিস্তি বিক্রি',
                '${p.totalInstallmentSalesCount} টি'),
            _line('ডাউন পেমেন্ট পাওয়া (সঙ্গে সঙ্গে)',
                Fmt.taka(p.totalDownPaymentReceived)),
            _line('পার্টনারদের মোট পাওনা ছিল',
                Fmt.taka(p.totalPartnerDue)),
            _line('ব্যাংকে এসেছে', Fmt.taka(p.totalPartnerReceived)),
            _line('এখনো বাকি', Fmt.taka(p.totalPartnerOutstanding),
                bold: true),
            _line('মেয়াদোত্তীর্ণ বিক্রি',
                '${p.overdueSettlementCount} টি'),
            const SizedBox(height: 14),
            const Text('পার্টনার অনুযায়ী বাকি',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ...partnerIds.map((id) {
              final sales =
                  p.installmentSales.where((e) => e.partnerId == id);
              final first = sales.isEmpty ? null : sales.first;
              final name = first != null &&
                      id == 'other' &&
                      first.customPartnerName.isNotEmpty
                  ? first.customPartnerName
                  : partnerById(id).name;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15)),
                      const SizedBox(height: 4),
                      Text(
                          '${sales.length} টি বিক্রি • কোম্পানির কাছ থেকে মোট পাওনা ${Fmt.taka(p.receivableForPartner(id))} • ব্যাংকে এসেছে ${Fmt.taka(p.receivedForPartner(id))}'),
                      Text(
                          'এখনো বাকি: ${Fmt.taka(p.outstandingForPartner(id))}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800)),
                      Text(
                          'আলাদা হিসাব — ডাউন পেমেন্ট পাওয়া: ${Fmt.taka(p.downPaymentForPartner(id))} (কোম্পানির জমার সঙ্গে মেশানো হয়নি)',
                          style:
                              const TextStyle(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 14),
            const Text('ব্র্যান্ড অনুযায়ী বাকি',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ...kBrands
                .where((b) => p.salesForBrand(b.id).isNotEmpty)
                .map((b) => Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: b.color,
                          child: Text(b.name[0],
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                        ),
                        title: Text(b.name),
                        subtitle: Text(
                            '${p.salesForBrand(b.id).length} টি কিস্তি বিক্রি'),
                        trailing: Text(
                            Fmt.taka(p.outstandingForBrand(b.id)),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800)),
                      ),
                    )),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _line(String label, String value, {bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: AppColors.textSecondary)),
            Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      );
}
