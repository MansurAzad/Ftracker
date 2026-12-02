import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/cash_book_entry.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import 'add_cash_book_entry_screen.dart';
import 'bank_accounts_screen.dart';

/// ক্যাশ বুক (P2-4) — দিনভিত্তিক জমা/খরচের তালিকা,
/// দিনের শেষ জের, মাসের সারাংশ (ব্র্যান্ড অনুযায়ী)।
///
/// ব্যাংক ডিপোজিট খরচ নয় — ডিফল্টভাবে জমা/খরচ ও জেরের
/// হিসাব থেকে বাদ থাকে, আলাদা লাইনে দেখানো হয়। টগল
/// চালু করলে ডিপোজিটও ক্যাশ থেকে বেরিয়ে যাওয়া টাকা ধরে
/// জের থেকে বাদ যায়।
class CashBookScreen extends StatefulWidget {
  const CashBookScreen({super.key});

  @override
  State<CashBookScreen> createState() => _S();
}

class _S extends State<CashBookScreen> {
  DateTime _selectedDate = DateTime.now();
  String? _categoryFilter;
  bool _includeBankDeposits = false;

  String _categoryName(String category) {
    if (category == 'other') return 'অন্যান্য';
    final found = kBrands.where((b) => b.id == category);
    return found.isEmpty ? category.toUpperCase() : found.first.name;
  }

  String _monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (d != null) setState(() => _selectedDate = d);
  }

  Future<void> _confirmDelete(
      BuildContext context, TrackerProvider p, CashBookEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('লাইনটি মুছবেন?'),
        content: Text(
            '“${e.type.labelBn} ${Fmt.taka(e.amount)}'
            '${e.note.isNotEmpty ? ' — ${e.note}' : ''}” মুছে যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok == true) await p.deleteCashBookEntry(e.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final day = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day);
    final closing = p.dailyClosingBalance(day,
        includeBankDeposits: _includeBankDeposits);
    final joma = p.jomaTotalForDate(day);
    final khoroch = p.khorochTotalForDate(day);
    final deposits = p.bankDepositTotalForDate(day);

    final entries = p.entriesForDate(day).where((e) {
      if (_categoryFilter != null && e.category != _categoryFilter) {
        return false;
      }
      return true;
    }).toList();

    final monthKey = _monthKey(_selectedDate);
    final monthLabel = TrackerProvider.monthLabel(monthKey);
    final jomaByCat = p.monthlyJomaByCategory(monthKey);
    final khorochByCat = p.monthlyKhorochByCategory(monthKey);
    final monthCats = {...jomaByCat.keys, ...khorochByCat.keys}.toList()
      ..sort();
    final monthDeposits = p.monthlyBankDepositTotal(monthKey);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ক্যাশ বুক'),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_balance_outlined),
            tooltip: 'ব্যাংক অ্যাকাউন্ট',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const BankAccountsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  AddCashBookEntryScreen(initialDate: day)),
        ),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- দিন বাছাই ----
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    tooltip: 'আগের দিন',
                    onPressed: () => setState(() =>
                        _selectedDate =
                            _selectedDate.subtract(
                                const Duration(days: 1))),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: _pickDate,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          Fmt.date(day),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    tooltip: 'পরের দিন',
                    onPressed: () => setState(() =>
                        _selectedDate =
                            _selectedDate.add(const Duration(days: 1))),
                  ),
                  TextButton(
                    onPressed: () => setState(
                        () => _selectedDate = DateTime.now()),
                    child: const Text('আজ'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ---- দিনের শেষ জের ----
          Card(
            color: AppColors.primarySoft,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('দিনের শেষ জের',
                      style: TextStyle(color: AppColors.textSecondary)),
                  const SizedBox(height: 4),
                  Text(
                    Fmt.taka(closing),
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                          child: _DayTotal(
                              label: 'জমা', amount: joma,
                              color: AppColors.success)),
                      Expanded(
                          child: _DayTotal(
                              label: 'খরচ', amount: khoroch,
                              color: AppColors.danger)),
                      Expanded(
                          child: _DayTotal(
                              label: 'ব্যাংক ডিপোজিট',
                              amount: deposits,
                              color: AppColors.info)),
                    ],
                  ),
                  if (p.totalOpeningBalance > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'ওপেনিং ব্যালেন্স: '
                        '${Fmt.taka(p.totalOpeningBalance)}',
                        style: const TextStyle(
                            color: AppColors.textSecondary),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // ---- ব্যাংক ডিপোজিট টগল ----
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('ব্যাংক ডিপোজিট জেরে ধরুন'),
            subtitle: const Text(
                'বন্ধ থাকলে ডিপোজিট খরচের হিসাবে ধরা হয় না — '
                'শুধু আলাদা লাইনে দেখানো হয়'),
            value: _includeBankDeposits,
            onChanged: (v) =>
                setState(() => _includeBankDeposits = v),
          ),
          // ---- বিভাগ ফিল্টার ----
          DropdownButtonFormField<String>(
            value: _categoryFilter,
            decoration: const InputDecoration(
              labelText: 'বিভাগ (ব্র্যান্ড)',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<String>(
                  value: null, child: Text('সব বিভাগ')),
              ...kBrands.map((b) => DropdownMenuItem(
                  value: b.id, child: Text(b.name))),
              const DropdownMenuItem<String>(
                  value: 'other', child: Text('অন্যান্য')),
            ],
            onChanged: (v) => setState(() => _categoryFilter = v),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const SizedBox(
              height: 220,
              child: EmptyState(
                title: 'এই দিনে কোনো লাইন নেই',
                subtitle: 'নিচের + বোতামে জমা বা খরচের লাইন যোগ করুন',
                icon: Icons.book_outlined,
              ),
            )
          else
            ...entries.map((e) {
              final isJoma = e.type == CashBookEntryType.joma;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isJoma
                        ? AppColors.successSoft
                        : AppColors.dangerSoft,
                    child: Icon(
                      isJoma
                          ? Icons.arrow_downward
                          : Icons.arrow_upward,
                      color: isJoma
                          ? AppColors.success
                          : AppColors.danger,
                    ),
                  ),
                  title: Text(
                    '${e.type.labelBn} • ${_categoryName(e.category)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      if (e.note.isNotEmpty) e.note,
                      if (e.isBankDeposit) 'ব্যাংক ডিপোজিট',
                      if (e.linkedSaleId != null)
                        'বিক্রি: ${e.linkedSaleId}',
                      if (e.linkedReceiptId != null)
                        'রিসিট: ${e.linkedReceiptId}',
                    ].join(' • '),
                  ),
                  isThreeLine: e.note.isNotEmpty ||
                      e.linkedSaleId != null ||
                      e.linkedReceiptId != null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        Fmt.taka(e.amount),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: isJoma
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red),
                        tooltip: 'মুছুন',
                        onPressed: () =>
                            _confirmDelete(context, p, e),
                      ),
                    ],
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            AddCashBookEntryScreen(existing: e)),
                  ),
                ),
              );
            }),
          const SizedBox(height: 20),
          // ---- মাসের সারাংশ ----
          Text(
            '$monthLabel — মাসের সারাংশ',
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _SummaryRow(
                      label: 'মোট জমা',
                      amount: p.monthlyJomaTotal(monthKey),
                      color: AppColors.success),
                  _SummaryRow(
                      label: 'মোট খরচ',
                      amount: p.monthlyKhorochTotal(monthKey),
                      color: AppColors.danger),
                  _SummaryRow(
                      label: 'ব্যাংক ডিপোজিট',
                      amount: monthDeposits,
                      color: AppColors.info),
                  const Divider(),
                  if (monthCats.isEmpty)
                    const Text(
                      'এই মাসে কোনো লাইন নেই',
                      style: TextStyle(
                          color: AppColors.textSecondary),
                    )
                  else
                    ...monthCats.map((c) => Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: 3),
                          child: Row(
                            children: [
                              Expanded(
                                  child: Text(
                                      _categoryName(c),
                                      style: const TextStyle(
                                          fontWeight:
                                              FontWeight.w600))),
                              Text(
                                'জমা ${Fmt.taka(jomaByCat[c] ?? 0)}',
                                style: const TextStyle(
                                    color: AppColors.success),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'খরচ ${Fmt.taka(khorochByCat[c] ?? 0)}',
                                style: const TextStyle(
                                    color: AppColors.danger),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}

class _DayTotal extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;
  const _DayTotal(
      {required this.label, required this.amount, required this.color});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          Text(Fmt.taka(amount),
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: color)),
        ],
      );
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;
  const _SummaryRow(
      {required this.label, required this.amount, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600))),
            Text(Fmt.taka(amount),
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: color)),
          ],
        ),
      );
}
