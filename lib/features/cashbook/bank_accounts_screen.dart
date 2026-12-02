import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../data/models/bank_account.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';

/// ব্যাংক অ্যাকাউন্টের তালিকা (P2-4) — নাম, ব্যাংক,
/// অ্যাকাউন্ট নম্বর ও ওপেনিং ব্যালেন্সসহ।
/// যোগ/সম্পাদনা একই ডায়ালগে; কোনো বানানো তথ্য নেই।
class BankAccountsScreen extends StatelessWidget {
  const BankAccountsScreen({super.key});

  Future<void> _confirmDelete(
      BuildContext context, TrackerProvider p, BankAccount a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('অ্যাকাউন্ট মুছবেন?'),
        content: Text('“${a.name}” মুছে যাবে।'),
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
    if (ok == true) await p.deleteBankAccount(a.id);
  }

  Future<void> _showForm(
      BuildContext context, TrackerProvider p, BankAccount? existing) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _AccountFormDialog(existing: existing),
    );
    if (result != true) return;
    // ডায়ালগ নিজে সেভ করে — এখানে আর কিছু করার নেই।
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final list = [...p.bankAccounts]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return Scaffold(
      appBar: AppBar(title: const Text('ব্যাংক অ্যাকাউন্ট')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showForm(context, p, null),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p.bankAccounts.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'এখনো কোনো ব্যাংক অ্যাকাউন্ট নেই',
                subtitle: 'নিচের + বোতামে দোকানের ব্যাংক অ্যাকাউন্ট '
                    'যোগ করুন — ওপেনিং ব্যালেন্স ক্যাশ বইয়ের '
                    'জেরের হিসাবে ধরা হয়।',
                icon: Icons.account_balance_outlined,
              ),
            )
          else ...[
            Card(
              color: AppColors.primarySoft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Expanded(
                        child: Text('মোট ওপেনিং ব্যালেন্স',
                            style: TextStyle(
                                fontWeight: FontWeight.w600))),
                    Text(
                      Fmt.taka(p.totalOpeningBalance),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            ...list.map((a) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: const Icon(
                          Icons.account_balance_outlined,
                          color: AppColors.primaryDark),
                    ),
                    title: Text(a.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      [
                        if (a.bankName.isNotEmpty) a.bankName,
                        if (a.accountNo.isNotEmpty)
                          'অ্যাকাউন্ট: ${a.accountNo}',
                        'ওপেনিং: ${Fmt.taka(a.openingBalance)}',
                        if (!a.isActive) 'নিষ্ক্রিয়',
                      ].join(' • '),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.red),
                      tooltip: 'মুছুন',
                      onPressed: () => _confirmDelete(context, p, a),
                    ),
                    onTap: () => _showForm(context, p, a),
                  ),
                )),
          ],
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}

/// অ্যাকাউন্ট যোগ/সম্পাদনার ডায়ালগ — সেভ নিজে করে।
class _AccountFormDialog extends StatefulWidget {
  final BankAccount? existing;
  const _AccountFormDialog({this.existing});

  @override
  State<_AccountFormDialog> createState() => _D();
}

class _D extends State<_AccountFormDialog> {
  final name = TextEditingController();
  final bankName = TextEditingController();
  final accountNo = TextEditingController();
  final openingBalance = TextEditingController();
  bool isActive = true;
  String? error;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    if (a != null) {
      name.text = a.name;
      bankName.text = a.bankName;
      accountNo.text = a.accountNo;
      openingBalance.text = a.openingBalance.toString();
      isActive = a.isActive;
    }
  }

  @override
  void dispose() {
    name.dispose();
    bankName.dispose();
    accountNo.dispose();
    openingBalance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'অ্যাকাউন্টের নাম লিখুন');
      return;
    }
    final balance = int.tryParse(openingBalance.text.trim());
    if (balance == null || balance < 0) {
      setState(() => error = 'সঠিক ওপেনিং ব্যালেন্স লিখুন (০ বা বেশি)');
      return;
    }
    final p = context.read<TrackerProvider>();
    final a = widget.existing;
    if (a == null) {
      await p.addBankAccount(BankAccount(
        id: newId(),
        name: name.text.trim(),
        bankName: bankName.text.trim(),
        accountNo: accountNo.text.trim(),
        openingBalance: balance,
        isActive: isActive,
        createdAt: DateTime.now(),
      ));
    } else {
      await p.updateBankAccount(a.copyWith(
        name: name.text.trim(),
        bankName: bankName.text.trim(),
        accountNo: accountNo.text.trim(),
        openingBalance: balance,
        isActive: isActive,
      ));
    }
    if (mounted) Navigator.pop(context, true);
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'অ্যাকাউন্ট সম্পাদনা' : 'নতুন ব্যাংক অ্যাকাউন্ট'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: _dec('অ্যাকাউন্টের নাম', 'যেমন: ফিরোজা মূল হিসাব'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: bankName,
              decoration: _dec('ব্যাংকের নাম', 'যেমন: ডাচ-বাংলা ব্যাংক'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: accountNo,
              decoration: _dec('অ্যাকাউন্ট নম্বর (ঐচ্ছিক)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: openingBalance,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly
              ],
              decoration: _dec('ওপেনিং ব্যালেন্স (৳)', 'যেমন ০'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('সক্রিয় অ্যাকাউন্ট'),
              subtitle: const Text(
                  'নিষ্ক্রিয় অ্যাকাউন্টের ওপেনিং ব্যালেন্স '
                  'জেরের হিসাবে ধরা হয় না'),
              value: isActive,
              onChanged: (v) => setState(() => isActive = v),
            ),
            if (error != null)
              Text(error!,
                  style: const TextStyle(
                      color: Colors.red, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('বাতিল')),
        FilledButton(onPressed: _save, child: const Text('সংরক্ষণ করুন')),
      ],
    );
  }
}
