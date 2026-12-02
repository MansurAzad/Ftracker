import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/validators.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';

/// নতুন ক্লেইম যোগ করার ফর্ম।
/// পরিমাণ হিসাব থেকে বের করা হয় (প্রতি ইউনিটের টাকা ×
/// ওই মাসে ওই ব্র্যান্ডের অর্জিত সংখ্যা), তবে হাতে বদলানো
/// যায় — বদলালে নোট দেখানো হয়। কোনো হার/টার্গেট এখানে
/// বানানো হয় না; সব ইউজারের লেখা নিয়ম ও টার্গেট থেকে আসে।
class AddClaimScreen extends StatefulWidget {
  const AddClaimScreen({super.key});

  @override
  State<AddClaimScreen> createState() => _S();
}

class _S extends State<AddClaimScreen> {
  final _formKey = GlobalKey<FormState>();

  String? brandId;
  IncentiveRule? rule;
  DateTime claimDate = DateTime.now();

  final title = TextEditingController();
  final amount = TextEditingController();
  bool _amountEdited = false;

  /// ঐচ্ছিক সাপোর্টিং ডকুমেন্ট (ছবি/PDF) — না থাকলে ''।
  String _documentPath = '';

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    super.dispose();
  }

  // পরিমাণ পড়া — শেয়ার্ড validators.parseAmount ব্যবহার
  // হয় (বাংলা সংখ্যাও পড়ে; খালি/ভুল লেখায় null দেয়, ০ নয়)।

  static String _bn(String s) {
    const en = '0123456789';
    const bn = '০১২৩৪৫৬৭৮৯';
    final buf = StringBuffer();
    for (final ch in s.split('')) {
      final i = en.indexOf(ch);
      buf.write(i >= 0 ? bn[i] : ch);
    }
    return buf.toString();
  }

  static String _monthOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// FZ-CLM-YYYYMM-XXXX — XXXX হলো ওই মাসের ক্লেইমের
  /// ক্রমিক নম্বর (ওই মাসে যত ক্লেইম আছে + ১)।
  String _referenceNo(TrackerProvider p) {
    final month = p.selectedMonth;
    final yyyymm = month.replaceAll('-', '');
    final count =
        p.claims.where((c) => _monthOf(c.date) == month).length;
    final seq = (count + 1).toString().padLeft(4, '0');
    return 'FZ-CLM-$yyyymm-$seq';
  }

  void _onBrandChanged(String? v) {
    setState(() {
      brandId = v;
      rule = null;
      title.clear();
      amount.clear();
      _amountEdited = false;
    });
  }

  void _onRuleChanged(IncentiveRule? r, TrackerProvider p) {
    setState(() {
      rule = r;
      _amountEdited = false;
      if (r == null) {
        title.clear();
        amount.clear();
        return;
      }
      title.text = r.title;
      final computed = p.earnedForRule(r, p.selectedMonth);
      amount.text =
          computed > 0 ? computed.toStringAsFixed(0) : '';
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: claimDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => claimDate = d);
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path != null && path.isNotEmpty) {
      setState(() => _documentPath = path);
    }
  }

  void _save(TrackerProvider p, String referenceNo) {
    if (!_formKey.currentState!.validate()) return;
    final value = parseAmount(amount.text)!;
    final claim = Claim(
      id: newId(),
      brandId: brandId!,
      title: title.text.trim(),
      amount: value,
      status: ClaimStatus.pending,
      date: claimDate,
      referenceNo: referenceNo,
      documentPath: _documentPath,
    );
    p.addClaim(claim);
    Navigator.pop(context);
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final referenceNo = _referenceNo(p);

    final rulesForBrand = brandId == null
        ? const <IncentiveRule>[]
        : p.incentives.where((r) => r.brandId == brandId).toList();

    // ওই মাসে ওই ব্র্যান্ডের অর্জিত সংখ্যা — হিসাবের
    // সূত্রটা দেখানোর জন্য।
    final achievedQty = brandId == null
        ? 0
        : p.targets
            .where((t) => t.brandId == brandId && t.month == month)
            .fold(0, (s, t) => s + t.achievedQty);

    final computed =
        rule == null ? 0.0 : p.earnedForRule(rule!, month);
    final entered = parseAmount(amount.text);
    final differs = rule != null &&
        computed > 0 &&
        entered != null &&
        entered != computed;

    return Scaffold(
      appBar: AppBar(title: const Text('নতুন ক্লেইম')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              value: brandId,
              decoration: _dec('ব্র্যান্ড'),
              items: kBrands
                  .map((b) => DropdownMenuItem(
                      value: b.id, child: Text('${b.nameBn} (${b.name})')))
                  .toList(),
              validator: (v) =>
                  v == null ? 'ব্র্যান্ড বাছুন' : null,
              onChanged: _onBrandChanged,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<IncentiveRule>(
              value: rule,
              decoration: _dec('ইনসেনটিভ নিয়ম',
                  brandId == null ? 'আগে ব্র্যান্ড বাছুন' : null),
              items: rulesForBrand
                  .map((r) => DropdownMenuItem(
                        value: r,
                        child: Text(
                          '${r.title} • ${r.type.labelBn} • '
                          '${Fmt.taka(r.amountPerUnit)}/ইউনিট',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              validator: (v) =>
                  v == null ? 'ইনসেনটিভ নিয়ম বাছুন' : null,
              onChanged: rulesForBrand.isEmpty
                  ? null
                  : (r) => _onRuleChanged(r, p),
            ),
            if (brandId != null && rulesForBrand.isEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'এই ব্র্যান্ডের কোনো ইনসেনটিভ নিয়ম যোগ করা হয়নি — '
                'আগে ইনসেনটিভ ট্যাব থেকে নিয়ম যোগ করুন।',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: title,
              decoration: _dec('শিরোনাম'),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'শিরোনাম লিখুন'
                  : null,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('মাস: ${_bn(month)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  if (rule == null)
                    const Text(
                      'নিয়ম বাছলে এখানে হিসাব করা পরিমাণ দেখা যাবে।',
                      style: TextStyle(
                          color: AppColors.textSecondary),
                    )
                  else if (achievedQty == 0)
                    const Text(
                      'এই মাসে এই ব্র্যান্ডের কোনো অর্জিত পরিমাণ '
                      'পাওয়া যায়নি — পরিমাণ হাতে লিখুন।',
                      style: TextStyle(
                          color: AppColors.textSecondary),
                    )
                  else
                    Text(
                      'হিসাব: ${_bn(Fmt.taka(rule!.amountPerUnit))} '
                      '× ${_bn('$achievedQty')}টি = '
                      '${_bn(Fmt.taka(computed))}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: _dec('ক্লেইমের পরিমাণ (৳)'),
              onChanged: (_) =>
                  setState(() => _amountEdited = true),
              validator: (v) {
                final text = (v ?? '').trim();
                if (text.isEmpty) return 'পরিমাণ লিখুন';
                final parsed = parseAmount(text);
                if (parsed == null) {
                  return 'সঠিক সংখ্যা লিখুন';
                }
                if (parsed <= 0) {
                  return 'পরিমাণ ০-এর বেশি হতে হবে';
                }
                return null;
              },
            ),
            if (differs && _amountEdited) ...[
              const SizedBox(height: 8),
              Text(
                'নোট: এই পরিমাণ হিসাব করা পরিমাণ '
                '(${_bn(Fmt.taka(computed))}) থেকে আলাদা।',
                style: const TextStyle(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('ক্লেইমের তারিখ'),
              subtitle: Text(Fmt.date(claimDate)),
              trailing:
                  const Icon(Icons.calendar_month_outlined),
              onTap: _pickDate,
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long_outlined,
                      color: AppColors.primary),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ক্লেইম রেফারেন্স নম্বর',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12)),
                      Text(referenceNo,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // ---- ঐচ্ছিক ডকুমেন্ট সংযুক্তি ----
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.attach_file_outlined,
                          color: AppColors.primary),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('সাপোর্টিং ডকুমেন্ট (ঐচ্ছিক)',
                            style: TextStyle(
                                fontWeight: FontWeight.w700)),
                      ),
                      TextButton.icon(
                        onPressed: _pickDocument,
                        icon: const Icon(Icons.upload_file_outlined,
                            size: 18),
                        label: Text(_documentPath.isEmpty
                            ? 'ফাইল বাছুন'
                            : 'বদলান'),
                      ),
                    ],
                  ),
                  if (_documentPath.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.description_outlined,
                            size: 16,
                            color: AppColors.textSecondary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _documentPath.split('/').last,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AppColors.textSecondary),
                          ),
                        ),
                        IconButton(
                          tooltip: 'ডকুমেন্ট সরান',
                          icon: const Icon(Icons.close,
                              color: AppColors.danger, size: 18),
                          onPressed: () =>
                              setState(() => _documentPath = ''),
                        ),
                      ],
                    ),
                  ] else
                    const Text(
                      'ক্লেইমের প্রমাণ হিসেবে ছবি বা PDF যোগ করা যায়।',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => _save(p, referenceNo),
              child: const Text('সংরক্ষণ করুন'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
