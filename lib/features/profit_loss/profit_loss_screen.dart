import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/backup/backup_service.dart';
import '../../data/models/stock.dart';
import '../../data/profit/profit_calc.dart' as profit_calc;
import '../../data/providers/tracker_provider.dart';
import '../../data/reports/profit_loss_export.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/stat_card.dart';

/// লাভ-ক্ষতি (P&L) — শুধু provider-এর আগে থেকে হিসাব করা
/// profit API ব্যবহার করে; এখানে কোনো নতুন লাভের সূত্র নেই।
///
/// সূত্র (বাংলায়, স্ক্রিনেও দেখানো হয়):
///   প্রতি বিক্রির লাভ = বিক্রয়মূল্য − ক্রয়মূল্য − ফাইন্যান্স ফি
///     (EMI হলে; নগদে ফি ০)
///   নিট লাভ/ক্ষতি = সব বিক্রির লাভের যোগফল + অর্জিত ইনসেনটিভ
///     − ক্যাশ বুকের খরচ
/// ফি প্রতি বিক্রির লাভের ভেতরেই একবার বাদ গেছে — বিবরণীতে
/// সেটি আর আলাদা করে বাদ দেওয়া হয় না (শুধু তথ্য হিসেবে
/// দেখানো হয়)। ইনসেনটিভ মাস/নিয়মভিত্তিক — প্রতি বিক্রিতে
/// ভাগ করা হয় না, আলাদা লাইনে দেখানো হয়।
///
/// সীমা (জেনে রাখা ভালো):
/// - এক্সপোর্ট: নিচে PDF ও Excel বোতাম আছে — ReportsScreen-এর
///   মতোই BackupService.shareFile দিয়ে শেয়ার হয়। PDF
///   ইংরেজিতে হয় (ফন্টে বাংলা গ্লিফ নেই), Excel বাংলায়।
///   এক্সপোর্টে নির্বাচিত সময়কাল / ব্র্যান্ড / চ্যানেলের
///   ফিল্টার করা বিক্রিই যায় — 'শুধু লসের পণ্য' / 'শুধু
///   অজানা খরচ' টগল এক্সপোর্টে ধরা হয় না, সব সারি যায়।
/// - ক্যাশ বুকের খরচের provider মেথডে (cashExpensesForPeriod)
///   ব্র্যান্ড ফিল্টার নেই — ব্র্যান্ড বাছলেও খরচ পুরো সময়ের
///   মোটই দেখানো হয়, নিচে সেটি লেখা থাকে।
/// - স্টকের মূল্য সবসময় বর্তমান স্টকের (সময়কালের নয়)।
class ProfitLossScreen extends StatefulWidget {
  const ProfitLossScreen({super.key});

  @override
  State<ProfitLossScreen> createState() => _S();
}

/// প্রতি বিক্রির তালিকার সাজানো।
enum _SaleSort { lossFirst, profitFirst, newest }

class _S extends State<ProfitLossScreen> {
  /// 0 = এই মাস, 1 = গত মাস, 2 = কাস্টম পরিসর (মাসের পরিসর)।
  int _periodMode = 0;

  /// কাস্টম পরিসরের শুরুর ও শেষের মাস ('yyyy-MM')।
  String? _rangeStartMonth;
  String? _rangeEndMonth;

  String? _brandId; // null = সব ব্র্যান্ড
  SaleType? _channel; // null = সব চ্যানেল

  /// শুধু লসের পণ্য (মডেল-তালিকায়)।
  bool _onlyLossProducts = false;

  /// শুধু অজানা-খরচের বিক্রি (প্রতি বিক্রির তালিকায়)।
  bool _onlyUnknown = false;

  _SaleSort _saleSort = _SaleSort.lossFirst;

  /// এক্সপোর্ট চলছে কি না (ReportsScreen-এর প্যাটার্ন)।
  bool _busyExport = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _export(Future<void> Function() buildAndShare) async {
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

  String _brandName(String brandId) => kBrands
      .firstWhere((b) => b.id == brandId, orElse: () => kBrands.first)
      .name;

  String _brandNameBn(String brandId) => kBrands
      .firstWhere((b) => b.id == brandId, orElse: () => kBrands.first)
      .nameBn;

  /// লাভ/ক্ষতির টাকা — null (অজানা) হলে 'অজানা'।
  String _profitText(double? v) {
    if (v == null) return 'অজানা';
    if (v < 0) return '- ${Fmt.taka(-v)}';
    return Fmt.taka(v);
  }

  Color? _profitColor(double? v) {
    if (v == null) return null;
    if (v < 0) return AppColors.danger;
    if (v > 0) return AppColors.success;
    return null;
  }

  Future<void> _pickRangeMonth(bool isStart, List<String> months) async {
    final current = isStart ? _rangeStartMonth : _rangeEndMonth;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(isStart ? 'শুরুর মাস' : 'শেষের মাস'),
        children: months
            .map((m) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, m),
                  child: Text(TrackerProvider.monthLabel(m)),
                ))
            .toList(),
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _rangeStartMonth = picked;
        if (_rangeEndMonth != null &&
            _rangeEndMonth!.compareTo(picked) < 0) {
          _rangeEndMonth = picked;
        }
      } else {
        _rangeEndMonth = picked;
        if (_rangeStartMonth != null &&
            _rangeStartMonth!.compareTo(picked) > 0) {
          _rangeStartMonth = picked;
        }
      }
    });
  }

  /// বিক্রির বিস্তারিত — বটম শিটে উপাদানভিত্তিক ভাঙন।
  /// SalesScreen-এ বিস্তারিত দেখানোর জন্য কোনো পুনঃব্যবহারযোগ্য
  /// রুট/স্ক্রিন নেই (সেখানে প্রাইভেট ডায়ালগ), তাই নতুন পূর্ণ
  /// বিস্তারিত স্ক্রিন না বানিয়ে এই বটম শিটেই ভাঙন দেখানো হয়।
  void _showSaleBreakdown(
      TrackerProvider p, profit_calc.SaleProfit profit) {
    SaleRecord? sale;
    for (final s in p.salesRecords) {
      if (s.id == profit.saleId) sale = s;
    }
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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(profit.model.isEmpty ? 'মডেল লেখা হয়নি' : profit.model,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('${_brandNameBn(profit.brandId)} (${_brandName(profit.brandId)})'
                ' • ${Fmt.date(profit.saleDate)}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            if (sale != null) ...[
              row('ধরন', sale.saleType.labelBn),
              if (sale.imei.isNotEmpty) row('IMEI', sale.imei),
              if (sale.customerName.isNotEmpty)
                row('ক্রেতা', sale.customerName),
              if (sale.customerPhone.isNotEmpty)
                row('ক্রেতার মোবাইল', sale.customerPhone),
              const Divider(height: 20),
            ],
            const Text('লাভের ভাঙন',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            row('বিক্রয়মূল্য', Fmt.taka(profit.salePrice)),
            row('ক্রয়মূল্য',
                profit.costPrice == null ? 'অজানা' : Fmt.taka(profit.costPrice!)),
            row('ফাইন্যান্স ফি',
                profit.feeTotal > 0
                    ? Fmt.taka(profit.feeTotal)
                    : '০ (নগদ বিক্রি)'),
            const Divider(height: 20),
            row('লাভ / ক্ষতি', _profitText(profit.profit),
                bold: true, valueColor: _profitColor(profit.profit)),
            if (profit.profit == null) ...[
              const SizedBox(height: 12),
              const Text(
                'ক্রয়মূল্য দেওয়া হয়নি — তাই এই বিক্রির লাভ অজানা, '
                'মোটে ধরা হয়নি। স্টক বা বিক্রি থেকে ক্রয়মূল্য '
                'বসান, তাহলে লাভ দেখা যাবে।',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;
    final isCustom = _periodMode == 2;

    // ---- সময়কাল: মাসগুলো, তারিখের সীমা, লেবেল ----
    late final List<String> periodMonths;
    late final String periodLabel;
    late final DateTime from;
    late final DateTime to;
    if (!isCustom) {
      periodMonths = [month];
      periodLabel = TrackerProvider.monthLabel(month);
      final parts = month.split('-');
      final y = int.tryParse(parts.isNotEmpty ? parts[0] : '') ??
          DateTime.now().year;
      final m = int.tryParse(parts.length > 1 ? parts[1] : '') ??
          DateTime.now().month;
      from = DateTime(y, m, 1);
      to = DateTime(y, m + 1, 0);
    } else {
      final start = _rangeStartMonth ?? month;
      final end = _rangeEndMonth ?? month;
      periodMonths = _monthsInRange(start, end);
      periodLabel =
          '${TrackerProvider.monthLabel(start)} – ${TrackerProvider.monthLabel(end)}';
      final sParts = start.split('-');
      final eParts = end.split('-');
      final sy = int.tryParse(sParts.isNotEmpty ? sParts[0] : '') ??
          DateTime.now().year;
      final sm = int.tryParse(sParts.length > 1 ? sParts[1] : '') ??
          DateTime.now().month;
      final ey = int.tryParse(eParts.isNotEmpty ? eParts[0] : '') ??
          DateTime.now().year;
      final em = int.tryParse(eParts.length > 1 ? eParts[1] : '') ??
          DateTime.now().month;
      from = DateTime(sy, sm, 1);
      to = DateTime(ey, em + 1, 0);
    }

    // ---- ফিল্টার করা বিক্রির লাভ ----
    final profits = p.profitsForPeriod(
      from: from,
      to: to,
      brandId: _brandId,
      channel: _channel,
    );
    final summary = profit_calc.summarize(profits);

    // ---- অর্জিত ইনসেনটিভ: একক মাসে ওই মাসের, কাস্টম পরিসরে
    // পরিসরের প্রতিটি মাসের যোগফল। ব্র্যান্ড বাছা থাকলে ওই
    // ব্র্যান্ডের অংশটুকুই (earnedByBrand) ধরা হয়।
    var earnedIncentive = 0.0;
    for (final m in periodMonths) {
      if (_brandId != null) {
        earnedIncentive += p.earnedByBrand(m)[_brandId] ?? 0;
      } else {
        earnedIncentive += p.earnedIncentiveForMonth(m);
      }
    }

    // ---- ক্যাশ বুকের খরচ (ব্যাংক ডিপোজিট বাদ — provider-ই বাদ দেয়) ----
    final cashExpenses = p.cashExpensesForPeriod(from: from, to: to);

    // ---- লাভ-ক্ষতির বিবরণী (ফি এখানে আর বাদ যায় না — ফি
    // ইতিমধ্যে প্রতি বিক্রির লাভের ভেতরে বাদ গেছে) ----
    final statement = profit_calc.statementForPeriod(
      sales: profits,
      earnedIncentive: earnedIncentive,
      cashExpenses: cashExpenses,
      totalFees: summary.totalFees,
    );

    // ---- মডেল / ব্র্যান্ড অনুযায়ী গ্রুপ ----
    var modelGroups = profit_calc.groupByModel(profits);
    // ডিফল্ট: লাভ কম — আগে (সবচেয়ে খারাপ আগে)।
    modelGroups.sort((a, b) => a.profit.compareTo(b.profit));
    if (_onlyLossProducts) {
      modelGroups =
          modelGroups.where((g) => g.profit < 0).toList();
    }
    final brandGroups = profit_calc.groupByBrand(profits)
      ..sort((a, b) => a.profit.compareTo(b.profit));

    // ---- প্রতি বিক্রির তালিকা: সাজানো + অজানা-খরচ ফিল্টার ----
    final saleById = <String, SaleRecord>{
      for (final s in p.salesRecords) s.id: s,
    };
    var saleList = List.of(profits);
    if (_onlyUnknown) {
      saleList = saleList.where((e) => !e.hasKnownCost).toList();
    }
    switch (_saleSort) {
      case _SaleSort.lossFirst:
        // অজানা-খরচের বিক্রি শেষে, তারপর লাভ কম — আগে।
        saleList.sort((a, b) {
          if (a.profit == null && b.profit == null) return 0;
          if (a.profit == null) return 1;
          if (b.profit == null) return -1;
          return a.profit!.compareTo(b.profit!);
        });
      case _SaleSort.profitFirst:
        saleList.sort((a, b) {
          if (a.profit == null && b.profit == null) return 0;
          if (a.profit == null) return 1;
          if (b.profit == null) return -1;
          return b.profit!.compareTo(a.profit!);
        });
      case _SaleSort.newest:
        saleList.sort((a, b) => b.saleDate.compareTo(a.saleDate));
    }

    // ---- স্টক (বর্তমান — সময়কালের নয়) ----
    final unsoldValue = p.unsoldStockValue();
    final unsoldUnknown = p.unsoldStockUnknownCostCount;
    final inStockCount = p.inStockItems.length;

    final netIsLoss = statement.netProfit < 0;
    final netColor = netIsLoss ? AppColors.danger : AppColors.success;
    final netSoft =
        netIsLoss ? AppColors.dangerSoft : AppColors.successSoft;
    // কোনো ক্রয়মূল্যই দেওয়া হয়নি কি না (ফিল্টার করা বিক্রিতে)।
    final noKnownCost =
        profits.isNotEmpty && summary.knownCount == 0;

    return Scaffold(
      appBar: AppBar(title: const Text('লাভ-ক্ষতি')),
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
                      child: OutlinedButton.icon(
                        onPressed: () => _pickRangeMonth(true, months),
                        icon: const Icon(Icons.calendar_month_outlined,
                            size: 18),
                        label: Text(
                            'শুরু: ${TrackerProvider.monthLabel(_rangeStartMonth ?? month)}'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickRangeMonth(false, months),
                        icon: const Icon(Icons.calendar_month_outlined,
                            size: 18),
                        label: Text(
                            'শেষ: ${TrackerProvider.monthLabel(_rangeEndMonth ?? month)}'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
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
          // ---- ফিল্টার: ব্র্যান্ড ও চ্যানেল ----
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
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _chip('সব চ্যানেল', _channel == null, () {
                          setState(() => _channel = null);
                        }),
                        _chip('নগদ', _channel == SaleType.cash, () {
                          setState(() => _channel = SaleType.cash);
                        }),
                        _chip('কিস্তি', _channel == SaleType.emi, () {
                          setState(() => _channel = SaleType.emi);
                        }),
                      ],
                    ),
                  ),
                  if (_brandId != null || _channel != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _brandId = null;
                          _channel = null;
                        }),
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('ফিল্টার পরিষ্কার করুন'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ---- সূত্র ----
          Card(
            color: AppColors.primarySoft,
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('হিসাবের সূত্র',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text(
                      'প্রতি বিক্রির লাভ = বিক্রয়মূল্য − ক্রয়মূল্য − ফাইন্যান্স ফি (EMI হলে; নগদে ০)।'),
                  SizedBox(height: 4),
                  Text(
                      'নিট লাভ/ক্ষতি = সব বিক্রির লাভের যোগফল + অর্জিত ইনসেনটিভ − ক্যাশ বুকের খরচ।'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // ---- এক্সপোর্ট (ReportsScreen-এর প্যাটার্ন) ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('এক্সপোর্ট',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15)),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busyExport
                            ? null
                            : () => _export(() async {
                                  final file =
                                      await ProfitLossExport.profitLossPdf(
                                    profits: profits,
                                    modelGroups:
                                        profit_calc.groupByModel(profits),
                                    summary: summary,
                                    statement: statement,
                                    salesById: saleById,
                                    brandName: _brandName,
                                    title:
                                        'Profit & Loss — $periodLabel',
                                    generatedAt: DateTime.now(),
                                  );
                                  await BackupService.shareFile(file);
                                }),
                        icon: const Icon(Icons.picture_as_pdf_outlined,
                            size: 18),
                        label: const Text('PDF'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _busyExport
                            ? null
                            : () => _export(() async {
                                  final file = await ProfitLossExport
                                      .profitLossExcel(
                                    profits: profits,
                                    modelGroups:
                                        profit_calc.groupByModel(profits),
                                    summary: summary,
                                    statement: statement,
                                    salesById: saleById,
                                    brandName: _brandNameBn,
                                    title: 'লাভ-ক্ষতি — $periodLabel',
                                  );
                                  await BackupService.shareFile(file);
                                }),
                        icon: const Icon(Icons.table_chart_outlined,
                            size: 18),
                        label: const Text('Excel'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${profits.length} টি বিক্রি • PDF ইংরেজিতে হয় '
                    '(ফন্টে বাংলা গ্লিফ নেই), Excel বাংলায়। '
                    'ফিল্টার করা বিক্রিই এক্সপোর্ট হয়।',
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
                  if (_busyExport) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('$periodLabel-এর হিসাব',
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (profits.isEmpty) ...[
            const SizedBox(
              height: 220,
              child: EmptyState(
                title: 'এই সময়ে কোনো বিক্রি নেই',
                subtitle: 'অন্য সময়কাল, ব্র্যান্ড বা চ্যানেল বেছে দেখুন, '
                    'অথবা বিক্রি যোগ করুন।',
                icon: Icons.point_of_sale_outlined,
              ),
            ),
          ] else ...[
            // ---- খরচের পর নিট লাভ/ক্ষতি — সবচেয়ে বড় কার্ড ----
            Card(
              color: netSoft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                            netIsLoss
                                ? Icons.trending_down_outlined
                                : Icons.trending_up_outlined,
                            color: netColor,
                            size: 28),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('খরচের পর নিট লাভ/ক্ষতি',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      netIsLoss
                          ? 'ক্ষতি ${Fmt.taka(-statement.netProfit)}'
                          : Fmt.taka(statement.netProfit),
                      style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: netColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'বিক্রির লাভ ${Fmt.taka(statement.grossSaleProfit)}'
                      ' + ইনসেনটিভ ${Fmt.taka(earnedIncentive)}'
                      ' − খরচ ${Fmt.taka(cashExpenses)}',
                      style: const TextStyle(
                          color: AppColors.textSecondary),
                    ),
                    if (summary.unknownCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'নোট: ${summary.unknownCount} টি বিক্রির ক্রয়মূল্য '
                          'অজানা বলে এই নিটে ধরা হয়নি।',
                          style: const TextStyle(
                              color: AppColors.textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // ---- সারসংক্ষেপের কার্ড ----
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
              children: [
                StatCard(
                    title: 'মোট বিক্রি (${profits.length} টি)',
                    value: Fmt.taka(summary.totalSaleValue),
                    icon: Icons.point_of_sale_outlined,
                    color: AppColors.primary),
                StatCard(
                    title: 'মোট ক্রয়মূল্য',
                    value: Fmt.taka(summary.totalCost),
                    icon: Icons.shopping_bag_outlined,
                    color: AppColors.info),
                StatCard(
                    title: 'মোট লাভ',
                    value: Fmt.taka(summary.totalProfit),
                    icon: Icons.trending_up_outlined,
                    color: AppColors.success),
                StatCard(
                    title: 'মোট ক্ষতি',
                    value: Fmt.taka(summary.totalLoss),
                    icon: Icons.trending_down_outlined,
                    color: AppColors.danger),
                StatCard(
                    title: 'বিক্রির নিট লাভ/ক্ষতি',
                    value: _profitText(summary.netProfit),
                    icon: Icons.calculate_outlined,
                    color: summary.netProfit < 0
                        ? AppColors.danger
                        : AppColors.success),
                StatCard(
                    title: 'মোট ফি (লাভের ভেতরেই বাদ গেছে)',
                    value: Fmt.taka(summary.totalFees),
                    icon: Icons.account_balance_outlined,
                    color: AppColors.warning),
                StatCard(
                    title: 'মোট ইনসেনটিভ (অর্জিত)',
                    value: Fmt.taka(earnedIncentive),
                    icon: Icons.payments_outlined,
                    color: AppColors.warning),
                StatCard(
                    title: 'মোট খরচ (ক্যাশ বুক)',
                    value: Fmt.taka(cashExpenses),
                    icon: Icons.receipt_long_outlined,
                    color: AppColors.danger),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'মোটগুলো শুধু ক্রয়মূল্য-জানা বিক্রির ওপর ধরা — '
              'অজানা-খরচের বিক্রি মোটে ধরা হয়নি। খরচে ব্যাংক '
              'ডিপোজিট ধরা হয় না (ডিপোজিট খরচ নয়)। ব্র্যান্ড '
              'বাছলেও খরচ পুরো সময়ের মোটই দেখানো হয়।',
              style:
                  TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            // ---- অজানা ক্রয়মূল্যের ব্যানার ----
            if (summary.unknownCount > 0)
              Card(
                color: AppColors.warningSoft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning_amber_outlined,
                              color: AppColors.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${summary.unknownCount} টি বিক্রির ক্রয়মূল্য দেওয়া হয়নি — সেগুলোর লাভ অজানা, মোটে ধরা হয়নি',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => setState(() {
                          _onlyUnknown = true;
                          _saleSort = _SaleSort.newest;
                        }),
                        icon: const Icon(Icons.visibility_outlined,
                            size: 18),
                        label: const Text('অজানা ক্রয়মূল্যের বিক্রি দেখুন'),
                      ),
                    ],
                  ),
                ),
              ),
            if (summary.unknownCount > 0) const SizedBox(height: 8),
            // ---- কোনো ক্রয়মূল্যই নেই — নির্দেশনা ----
            if (noKnownCost)
              const Card(
                color: AppColors.infoSoft,
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'কোনো ক্রয়মূল্য দেওয়া হয়নি — স্টক বা বিক্রি '
                    'থেকে ক্রয়মূল্য বসান, তাহলে লাভ দেখা যাবে।',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            if (noKnownCost) const SizedBox(height: 8),
            const SizedBox(height: 12),
            // ---- পণ্য অনুযায়ী (মডেল) ----
            Row(
              children: [
                const Expanded(
                  child: Text('পণ্য অনুযায়ী লাভ-ক্ষতি',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                FilterChip(
                  label: const Text('শুধু লসের পণ্য'),
                  selected: _onlyLossProducts,
                  onSelected: (v) =>
                      setState(() => _onlyLossProducts = v),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'লাভ কম — আগে সাজানো (সবচেয়ে খারাপ আগে)। লসের সারি '
              'লাল, লাভের সারি সবুজ।',
              style:
                  TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 8),
            if (modelGroups.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'এই ফিল্টারে কোনো লসের পণ্য নেই — সব পণ্যেই লাভ '
                    'হয়েছে, অথবা কোনো পণ্যেরই ক্রয়মূল্য জানা নেই।',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              )
            else
              Card(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('পণ্য')),
                      DataColumn(
                          label: Text('পরিমাণ'), numeric: true),
                      DataColumn(
                          label: Text('বিক্রি'), numeric: true),
                      DataColumn(
                          label: Text('ক্রয়মূল্য'), numeric: true),
                      DataColumn(
                          label: Text('লাভ / ক্ষতি'), numeric: true),
                      DataColumn(
                          label: Text('মার্জিন'), numeric: true),
                    ],
                    rows: modelGroups.map((g) {
                      final isLoss = g.profit < 0;
                      final isProfit = g.profit > 0;
                      final tint = isLoss
                          ? AppColors.dangerSoft
                          : (isProfit ? AppColors.successSoft : null);
                      final profitCell = g.qty == 0
                          ? 'অজানা'
                          : _profitText(g.profit);
                      return DataRow(
                        color: tint == null
                            ? null
                            : WidgetStateProperty.all(tint),
                        cells: [
                          DataCell(Text(
                            '${_brandName(g.brandId)}\n${g.model.isEmpty ? 'মডেল লেখা হয়নি' : g.model}'
                            '${g.unknownCount > 0 ? '\n(${g.unknownCount} টির ক্রয়মূল্য অজানা)' : ''}',
                          )),
                          DataCell(Text(Fmt.qty(g.qty))),
                          DataCell(Text(Fmt.taka(g.saleValue))),
                          DataCell(Text(g.qty == 0
                              ? 'অজানা'
                              : Fmt.taka(g.cost))),
                          DataCell(Text(profitCell,
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: g.qty == 0
                                      ? null
                                      : _profitColor(g.profit)))),
                          DataCell(Text(g.marginPct == null
                              ? '—'
                              : Fmt.percent(g.marginPct!))),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            // ---- প্রতি বিক্রির তালিকা ----
            Row(
              children: [
                const Expanded(
                  child: Text('প্রতি বিক্রির তালিকা',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                if (_onlyUnknown)
                  InputChip(
                    label: const Text('শুধু অজানা খরচ'),
                    onDeleted: () =>
                        setState(() => _onlyUnknown = false),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<_SaleSort>(
              value: _saleSort,
              decoration: const InputDecoration(
                labelText: 'সাজান',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                    value: _SaleSort.lossFirst,
                    child: Text('লস সবচেয়ে বেশি প্রথম')),
                DropdownMenuItem(
                    value: _SaleSort.profitFirst,
                    child: Text('লাভ সবচেয়ে বেশি প্রথম')),
                DropdownMenuItem(
                    value: _SaleSort.newest,
                    child: Text('নতুন প্রথম')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _saleSort = v);
              },
            ),
            const SizedBox(height: 8),
            if (saleList.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'এই ফিল্টারে কোনো বিক্রি নেই।',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              )
            else
              ...saleList.map((sp) {
                final sale = saleById[sp.saleId];
                final channelLabel = sale == null
                    ? ''
                    : ' • ${sale.saleType.labelBn}';
                return Card(
                  color: sp.isLoss
                      ? AppColors.dangerSoft
                      : (sp.profit != null && sp.profit! > 0
                          ? AppColors.successSoft
                          : null),
                  child: ListTile(
                    title: Text(
                        '${sp.model.isEmpty ? 'মডেল লেখা হয়নি' : sp.model}'
                        ' • ${Fmt.taka(sp.salePrice)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${_brandName(sp.brandId)} • ${Fmt.date(sp.saleDate)}'
                      '$channelLabel'
                      '${sp.saleId.isNotEmpty && sale?.imei.isNotEmpty == true ? '\nIMEI: ${sale!.imei}' : ''}'
                      '\nক্রয়মূল্য: ${sp.costPrice == null ? 'অজানা' : Fmt.taka(sp.costPrice!)}'
                      '${sp.feeTotal > 0 ? ' • ফি: ${Fmt.taka(sp.feeTotal)}' : ''}',
                    ),
                    isThreeLine: true,
                    trailing: Text(
                      _profitText(sp.profit),
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _profitColor(sp.profit)),
                    ),
                    onTap: () => _showSaleBreakdown(p, sp),
                  ),
                );
              }),
            const SizedBox(height: 20),
            // ---- ব্র্যান্ড অনুযায়ী ----
            const Text('ব্র্যান্ড অনুযায়ী লাভ-ক্ষতি',
                style:
                    TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...brandGroups.map((g) {
              final brand = kBrands.firstWhere(
                (b) => b.id == g.brandId,
                orElse: () => kBrands.first,
              );
              return Card(
                color: g.profit < 0
                    ? AppColors.dangerSoft
                    : (g.profit > 0 ? AppColors.successSoft : null),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                                '${brand.nameBn} (${brand.name})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15)),
                          ),
                          Text(_profitText(g.qty == 0 ? null : g.profit),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: g.qty == 0
                                      ? null
                                      : _profitColor(g.profit))),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                          '${Fmt.qty(g.qty)} টি বিক্রি • বিক্রি ${Fmt.taka(g.saleValue)}'
                          ' • ক্রয়মূল্য ${g.qty == 0 ? 'অজানা' : Fmt.taka(g.cost)}'
                          '${g.marginPct != null ? ' • মার্জিন ${Fmt.percent(g.marginPct!)}' : ''}'),
                      if (g.unknownCount > 0)
                        Text(
                            '${g.unknownCount} টি বিক্রির ক্রয়মূল্য অজানা — মোটে ধরা হয়নি',
                            style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12)),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 20),
            // ---- লাভ-ক্ষতির হিসাব (বিবরণী) ----
            const Text('লাভ-ক্ষতির হিসাব',
                style:
                    TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('আয়',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    _line('বিক্রির লাভ',
                        Fmt.taka(statement.grossSaleProfit)),
                    _line('অর্জিত ইনসেনটিভ',
                        '+ ${Fmt.taka(statement.earnedIncentive)}'),
                    const Divider(height: 20),
                    const Text('বাদ',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    _line('ক্যাশ বুকের খরচ',
                        '- ${Fmt.taka(statement.cashExpenses)}'),
                    const Divider(height: 20),
                    _line('নিট লাভ/ক্ষতি',
                        netIsLoss
                            ? 'ক্ষতি ${Fmt.taka(-statement.netProfit)}'
                            : Fmt.taka(statement.netProfit),
                        bold: true,
                        valueColor: netColor),
                    const SizedBox(height: 10),
                    Text(
                      'তথ্য হিসেবে — ফাইন্যান্স ফি (মোট): '
                      '${Fmt.taka(statement.totalFees)}। ফি ইতিমধ্যে '
                      'প্রতি বিক্রির লাভের ভেতরে বাদ গেছে, তাই উপরের '
                      'হিসাবে এটি আর আলাদা করে বাদ দেওয়া হয়নি — '
                      'দুবার বাদ দিলে নিট ভুল হবে।',
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12),
                    ),
                    if (_brandId != null)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'ব্র্যান্ড বাছা আছে — ইনসেনটিভ ওই ব্র্যান্ডের '
                          'অংশটুকুই ধরা হয়েছে; খরচ পুরো সময়ের মোট।',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            // ---- স্টকে আটকে থাকা টাকা ----
            const Text('স্টকে আটকে থাকা টাকা',
                style:
                    TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _line('স্টকে আছে', '$inStockCount টি ফোন'),
                    _line('ক্রয়মূল্যে মোট', Fmt.taka(unsoldValue),
                        bold: true),
                    if (unsoldUnknown > 0)
                      _line('ক্রয়মূল্য অজানা',
                          '$unsoldUnknown টি (মোটে ধরা হয়নি)'),
                    const SizedBox(height: 8),
                    const Text(
                      'স্টকে আটকে থাকা টাকা — লাভ/ক্ষতিতে ধরা হয়নি। '
                      'এটি বর্তমান স্টকের হিসাব, নির্বাচিত সময়কালের নয়।',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _line(String label, String value,
          {bool bold = false, Color? valueColor}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.textSecondary)),
            Text(value,
                style: TextStyle(
                    fontWeight:
                        bold ? FontWeight.w800 : FontWeight.w600,
                    color: valueColor)),
          ],
        ),
      );
}
