import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/theme/app_theme.dart';
import '../../data/backup/backup_service.dart';
import '../../data/models/incentive.dart';
import '../../data/models/installment_sale.dart';
import '../../data/providers/tracker_provider.dart';
import '../../data/reports/report_export.dart';
import '../../core/constants/brands.dart';
import '../../core/constants/finance_partners.dart';
import '../../core/utils/formatters.dart';

/// রিপোর্ট — মাসিক ও তারিখের পরিসরের ভিউ, ব্র্যান্ড /
/// পার্টনার / তারিখ / অবস্থা ফিল্টার, আর ইনসেনটিভ,
/// ক্লেইম ও টার্গেটের PDF + Excel এক্সপোর্ট।
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _S();
}

class _S extends State<ReportsScreen> {
  /// 0 = মাসিক (নির্বাচিত মাস), 1 = তারিখের পরিসর।
  int _viewMode = 0;

  String? _brandId; // null = সব ব্র্যান্ড
  String? _partnerId; // null = সব পার্টনার
  SettlementStatus? _status; // null = সব অবস্থা

  DateTime? _startDate;
  DateTime? _endDate;
  bool _busyExport = false;

  String _monthOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  DateTime get _rangeStart {
    if (_startDate != null) return _startDate!;
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  DateTime get _rangeEnd {
    if (_endDate != null) return _endDate!;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// পরিসরের ভেতরের মাসগুলো ('yyyy-MM', পুরোনো → নতুন)।
  List<String> _monthsInRange() {
    final start = _monthOf(_rangeStart);
    final end = _monthOf(_rangeEnd);
    final months = <String>[start];
    var m = start;
    while (m != end && months.length < 60) {
      m = TrackerProvider.addMonths(m, 1);
      months.add(m);
    }
    return months;
  }

  /// ভিউ অনুযায়ী তারিখের সীমা: মাসিক হলে নির্বাচিত মাস,
  /// নইলে বেছে নেওয়া পরিসর।
  bool _inViewRange(DateTime d, String month) {
    if (_viewMode == 0) return d.year.toString() == month.split('-')[0] &&
        d.month.toString().padLeft(2, '0') == month.split('-')[1];
    final day = DateTime(d.year, d.month, d.day);
    final start =
        DateTime(_rangeStart.year, _rangeStart.month, _rangeStart.day);
    final end = DateTime(_rangeEnd.year, _rangeEnd.month, _rangeEnd.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  String _brandNameEn(String brandId) {
    final found = kBrands.where((b) => b.id == brandId);
    return found.isEmpty ? brandId.toUpperCase() : found.first.name;
  }

  String _brandNameBn(String brandId) {
    final found = kBrands.where((b) => b.id == brandId);
    return found.isEmpty ? brandId.toUpperCase() : found.first.nameBn;
  }

  String _partnerName(String partnerId, String customName) =>
      partnerNameFor(partnerId, customName);

  Future<void> _pickStartDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _rangeStart,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) {
      setState(() {
        _startDate = d;
        if (_endDate != null && _endDate!.isBefore(d)) _endDate = d;
      });
    }
  }

  Future<void> _pickEndDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _rangeEnd,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) {
      setState(() {
        _endDate = d;
        if (_startDate != null && _startDate!.isAfter(d)) _startDate = d;
      });
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _export(
      Future<void> Function() buildAndShare) async {
    if (_busyExport) return;
    setState(() => _busyExport = true);
    try {
      await buildAndShare();
    } catch (e) {
      _toast('এক্সপোর্ট হয়নি: $e');
    } finally {
      if (mounted) setState(() => _busyExport = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;

    // ---- চার্ট ও টার্গেট এক্সপোর্টের জন্য টার্গেট ----
    // মাসিক: ওই মাসের সারি। পরিসর: পরিসরের সব মাসের যোগফল।
    List<BrandTarget> chartTargets;
    Map<String, double> earnedMap;
    String periodLabel;
    if (_viewMode == 0) {
      chartTargets = kBrands
          .map((b) =>
              p.targetFor(b.id, month) ??
              BrandTarget(brandId: b.id, month: month))
          .toList();
      earnedMap = p.earnedByBrand(month);
      periodLabel = TrackerProvider.monthLabel(month);
    } else {
      final rangeMonths = _monthsInRange();
      chartTargets = kBrands.map((b) {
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
      earnedMap = {};
      for (final m in rangeMonths) {
        p.earnedByBrand(m).forEach((brandId, v) {
          earnedMap[brandId] = (earnedMap[brandId] ?? 0) + v;
        });
      }
      periodLabel =
          '${Fmt.date(_rangeStart)} – ${Fmt.date(_rangeEnd)}';
    }

    // ---- ফিল্টার করা কিস্তি বিক্রি ----
    final filteredSales = p.installmentSales.where((s) {
      if (_brandId != null && s.brandId != _brandId) return false;
      if (_partnerId != null && s.partnerId != _partnerId) return false;
      if (_status != null && s.status() != _status) return false;
      return _inViewRange(s.saleDate, month);
    }).toList();

    // ---- ফিল্টার করা ক্লেইম (ব্র্যান্ড + তারিখ) ----
    final filteredClaims = p.claims.where((c) {
      if (_brandId != null && c.brandId != _brandId) return false;
      return _inViewRange(c.date, month);
    }).toList();

    // ---- ফিল্টার করা ইনসেনটিভ নিয়ম (ব্র্যান্ড) ----
    final filteredRules = _brandId == null
        ? p.incentives
        : p.incentives.where((r) => r.brandId == _brandId).toList();

    final partnerIds =
        filteredSales.map((e) => e.partnerId).toSet().toList();
    final allPartnerIds =
        p.installmentSales.map((e) => e.partnerId).toSet().toList();

    final filteredDown = filteredSales.fold<double>(
        0, (s, e) => s + e.downPayment);
    final filteredDue =
        filteredSales.fold<double>(0, (s, e) => s + e.partnerDue);
    final filteredReceived =
        filteredSales.fold<double>(0, (s, e) => s + e.partnerReceived);
    final filteredOutstanding = filteredSales.fold<double>(
        0, (s, e) => s + e.partnerOutstanding);
    final claimsTotal =
        filteredClaims.fold<double>(0, (s, c) => s + c.amount);

    double chartMax(Iterable<double> values) {
      var m = values.fold<double>(0, (a, b) => a > b ? a : b);
      if (m < 1) m = 1;
      return m * 1.2;
    }

    final maxQty = chartMax(chartTargets
        .expand((t) => [t.targetQty.toDouble(), t.achievedQty.toDouble()]));
    final maxAmount = chartMax(chartTargets
        .expand((t) => [t.targetAmount, t.achievedAmount]));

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
          // ---- ভিউ: মাসিক / তারিখের পরিসর ----
          SegmentedButton<int>(
            segments: const [
              ButtonSegment<int>(
                  value: 0,
                  label: Text('মাসিক'),
                  icon: Icon(Icons.calendar_month_outlined)),
              ButtonSegment<int>(
                  value: 1,
                  label: Text('তারিখের পরিসর'),
                  icon: Icon(Icons.date_range_outlined)),
            ],
            selected: {_viewMode},
            onSelectionChanged: (s) =>
                setState(() => _viewMode = s.first),
          ),
          const SizedBox(height: 12),
          // ---- মাস নির্বাচন (মাসিক ভিউয়ে) ----
          if (_viewMode == 0)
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
            )
          else
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.date_range_outlined),
                    title: const Text('শুরুর তারিখ'),
                    subtitle: Text(Fmt.date(_rangeStart)),
                    trailing:
                        const Icon(Icons.edit_calendar_outlined),
                    onTap: _pickStartDate,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.date_range_outlined),
                    title: const Text('শেষের তারিখ'),
                    subtitle: Text(Fmt.date(_rangeEnd)),
                    trailing:
                        const Icon(Icons.edit_calendar_outlined),
                    onTap: _pickEndDate,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // ---- ফিল্টার ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ফিল্টার',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    value: _brandId,
                    decoration: const InputDecoration(
                      labelText: 'ব্র্যান্ড',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('সব ব্র্যান্ড')),
                      ...kBrands.map((b) => DropdownMenuItem<String?>(
                            value: b.id,
                            child: Text('${b.nameBn} (${b.name})'),
                          )),
                    ],
                    onChanged: (v) => setState(() => _brandId = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    value: _partnerId,
                    decoration: const InputDecoration(
                      labelText: 'ফাইন্যান্স পার্টনার',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('সব পার্টনার')),
                      ...allPartnerIds.map((id) {
                        final first = p.installmentSales
                            .firstWhere((e) => e.partnerId == id);
                        return DropdownMenuItem<String?>(
                          value: id,
                          child: Text(_partnerName(
                              id, first.customPartnerName)),
                        );
                      }),
                    ],
                    onChanged: (v) => setState(() => _partnerId = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<SettlementStatus?>(
                    value: _status,
                    decoration: const InputDecoration(
                      labelText: 'সেটেলমেন্টের অবস্থা',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<SettlementStatus?>(
                          value: null, child: Text('সব অবস্থা')),
                      ...SettlementStatus.values.map((s) =>
                          DropdownMenuItem<SettlementStatus?>(
                            value: s,
                            child: Text(s.labelBn),
                          )),
                    ],
                    onChanged: (v) => setState(() => _status = v),
                  ),
                  if (_brandId != null ||
                      _partnerId != null ||
                      _status != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _brandId = null;
                          _partnerId = null;
                          _status = null;
                        }),
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('ফিল্টার পরিষ্কার করুন'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
              'ব্র্যান্ড অনুযায়ী টার্গেট বনাম অর্জন (পিস) — $periodLabel',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          SizedBox(
            height: 260,
            child: BarChart(
              BarChartData(
                maxY: maxQty,
                barGroups: List.generate(kBrands.length, (i) {
                  final t = chartTargets[i];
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
              'ব্র্যান্ড অনুযায়ী টার্গেট বনাম অর্জন (টাকা) — $periodLabel',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          SizedBox(
            height: 260,
            child: BarChart(
              BarChartData(
                maxY: maxAmount,
                barGroups: List.generate(kBrands.length, (i) {
                  final t = chartTargets[i];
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
          // ---- এক্সপোর্ট ----
          const Text('এক্সপোর্ট (PDF / Excel)',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text(
            'নিচের বোতামগুলো বর্তমান ফিল্টার (ব্র্যান্ড ও তারিখ) '
            'অনুযায়ী রিপোর্ট বানায়। PDF-এ বাংলা লেখা আসে না '
            '(ফন্টে বাংলা গ্লিফ নেই), তাই PDF ইংরেজিতে হয়; '
            'Excel-এ বাংলা থাকে।',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (_busyExport) const LinearProgressIndicator(),
          if (_busyExport) const SizedBox(height: 10),
          _exportRow(
            label: 'ইনসেনটিভ নিয়ম',
            countText: '${filteredRules.length} টি নিয়ম',
            onPdf: () => _export(() async {
              final file = await ReportExport.incentivesPdf(
                rules: filteredRules,
                brandName: _brandNameEn,
                title: 'Incentive Rules — $periodLabel',
                generatedAt: DateTime.now(),
              );
              await BackupService.shareFile(file);
            }),
            onExcel: () => _export(() async {
              final file = await ReportExport.incentivesExcel(
                rules: filteredRules,
                brandName: _brandNameBn,
                title: 'ইনসেনটিভ নিয়ম — $periodLabel',
              );
              await BackupService.shareFile(file);
            }),
          ),
          _exportRow(
            label: 'ক্লেইম',
            countText:
                '${filteredClaims.length} টি • মোট ${Fmt.taka(claimsTotal)}',
            onPdf: () => _export(() async {
              final file = await ReportExport.claimsPdf(
                claims: filteredClaims,
                brandName: _brandNameEn,
                title: 'Claims — $periodLabel',
                generatedAt: DateTime.now(),
              );
              await BackupService.shareFile(file);
            }),
            onExcel: () => _export(() async {
              final file = await ReportExport.claimsExcel(
                claims: filteredClaims,
                brandName: _brandNameBn,
                title: 'ক্লেইম — $periodLabel',
              );
              await BackupService.shareFile(file);
            }),
          ),
          _exportRow(
            label: 'টার্গেট বনাম অর্জন',
            countText: '${chartTargets.length} টি ব্র্যান্ড',
            onPdf: () => _export(() async {
              final file = await ReportExport.targetsPdf(
                targets: chartTargets,
                earnedByBrand: earnedMap,
                brandName: _brandNameEn,
                title: 'Targets vs Achieved — $periodLabel',
                generatedAt: DateTime.now(),
              );
              await BackupService.shareFile(file);
            }),
            onExcel: () => _export(() async {
              final file = await ReportExport.targetsExcel(
                targets: chartTargets,
                earnedByBrand: earnedMap,
                brandName: _brandNameBn,
                title: 'টার্গেট বনাম অর্জন — $periodLabel',
              );
              await BackupService.shareFile(file);
            }),
          ),
          const SizedBox(height: 28),
          const Text('কিস্তি বিক্রি — পার্টনার সেটেলমেন্ট রিপোর্ট',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (filteredSales.isEmpty)
            const Text(
              'এই ফিল্টারে কোনো কিস্তি বিক্রি নেই। অন্য ব্র্যান্ড, '
              'পার্টনার, অবস্থা বা তারিখ বেছে দেখুন।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else ...[
            _line('কিস্তি বিক্রি', '${filteredSales.length} টি'),
            _line('ডাউন পেমেন্ট পাওয়া (সঙ্গে সঙ্গে)',
                Fmt.taka(filteredDown)),
            _line('পার্টনারদের মোট পাওনা ছিল',
                Fmt.taka(filteredDue)),
            _line('ব্যাংকে এসেছে', Fmt.taka(filteredReceived)),
            _line('এখনো বাকি', Fmt.taka(filteredOutstanding),
                bold: true),
            _line('মেয়াদোত্তীর্ণ বিক্রি',
                '${filteredSales.where((e) => e.isOverdue()).length} টি'),
            const SizedBox(height: 14),
            const Text('পার্টনার অনুযায়ী বাকি',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ...partnerIds.map((id) {
              final sales =
                  filteredSales.where((e) => e.partnerId == id);
              final first = sales.isEmpty ? null : sales.first;
              final name = first != null &&
                      id == 'other' &&
                      first.customPartnerName.isNotEmpty
                  ? first.customPartnerName
                  : partnerById(id).name;
              final due = sales.fold<double>(
                  0, (s, e) => s + e.partnerDue);
              final received = sales.fold<double>(
                  0, (s, e) => s + e.partnerReceived);
              final outstanding = sales.fold<double>(
                  0, (s, e) => s + e.partnerOutstanding);
              final down = sales.fold<double>(
                  0, (s, e) => s + e.downPayment);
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
                          '${sales.length} টি বিক্রি • কোম্পানির কাছ থেকে মোট পাওনা ${Fmt.taka(due)} • ব্যাংকে এসেছে ${Fmt.taka(received)}'),
                      Text(
                          'এখনো বাকি: ${Fmt.taka(outstanding)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800)),
                      Text(
                          'আলাদা হিসাব — ডাউন পেমেন্ট পাওয়া: ${Fmt.taka(down)} (কোম্পানির জমার সঙ্গে মেশানো হয়নি)',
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
                .where((b) => filteredSales
                    .any((e) => e.brandId == b.id))
                .map((b) {
              final brandSales = filteredSales
                  .where((e) => e.brandId == b.id)
                  .toList();
              final outstanding = brandSales.fold<double>(
                  0, (s, e) => s + e.partnerOutstanding);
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
                  subtitle: Text(
                      '${brandSales.length} টি কিস্তি বিক্রি'),
                  trailing: Text(Fmt.taka(outstanding),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800)),
                ),
              );
            }),
            const SizedBox(height: 14),
            const Text('কিস্তি বিক্রির তালিকা',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ...filteredSales.map((s) => Card(
                  child: ListTile(
                    title: Text('${s.model} • ${_brandNameBn(s.brandId)}'),
                    subtitle: Text(
                      '${_partnerName(s.partnerId, s.customPartnerName)}'
                      ' • ${Fmt.date(s.saleDate)}'
                      ' • ${s.status().labelBn}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(Fmt.taka(s.totalPrice),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          'বাকি ${Fmt.taka(s.partnerOutstanding)}',
                          style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                )),
          ],
          const SizedBox(height: 28),
          // ---- ক্লেইমের তালিকা ----
          const Text('ক্লেইম রিপোর্ট',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (filteredClaims.isEmpty)
            const Text(
              'এই ফিল্টারে কোনো ক্লেইম নেই।',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else ...[
            _line('ক্লেইম', '${filteredClaims.length} টি'),
            _line('মোট পরিমাণ', Fmt.taka(claimsTotal), bold: true),
            const SizedBox(height: 6),
            ...filteredClaims.map((c) => Card(
                  child: ListTile(
                    title: Text(c.title),
                    subtitle: Text(
                      '${_brandNameBn(c.brandId)} • ${c.status.labelBn}'
                      '${c.referenceNo.isNotEmpty ? ' • ${c.referenceNo}' : ''}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(Fmt.taka(c.amount),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(Fmt.date(c.date),
                            style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12)),
                      ],
                    ),
                  ),
                )),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _exportRow({
    required String label,
    required String countText,
    required VoidCallback onPdf,
    required VoidCallback onExcel,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(countText,
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: onPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('PDF'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: onExcel,
              icon: const Icon(Icons.table_chart_outlined, size: 18),
              label: const Text('Excel'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(String label, String value, {bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.textSecondary)),
            Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      );
}
