import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../data/models/policy.dart';
import '../../data/providers/tracker_provider.dart';

/// পলিসি যোগ / সম্পাদনা করার ফর্ম — ব্র্যান্ড, শিরোনাম,
/// লেখা ও কার্যকরের তারিখ (effectiveFrom)।
/// কোনো বানানো লেখা নেই — সব ব্যবহারকারী লিখবেন।
class AddPolicyScreen extends StatefulWidget {
  final Policy? existing;
  final String? brandId;
  const AddPolicyScreen({super.key, this.existing, this.brandId});

  @override
  State<AddPolicyScreen> createState() => _S();
}

class _S extends State<AddPolicyScreen> {
  late String brandId;
  final title = TextEditingController();
  final body = TextEditingController();
  DateTime? effectiveFrom;
  String? error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    brandId = e?.brandId ?? widget.brandId ?? kBrands.first.id;
    if (e != null) {
      title.text = e.title;
      body.text = e.body;
      effectiveFrom = e.effectiveFrom;
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  Future<void> _pickEffectiveDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: effectiveFrom ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (d != null) setState(() => effectiveFrom = d);
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty) {
      setState(() => error = 'পলিসির শিরোনাম লিখুন');
      return;
    }
    final p = context.read<TrackerProvider>();
    final e = widget.existing;
    if (e == null) {
      await p.addPolicy(Policy(
        id: newId(),
        brandId: brandId,
        title: title.text.trim(),
        body: body.text.trim(),
        effectiveFrom: effectiveFrom,
        createdAt: DateTime.now(),
      ));
    } else {
      await p.updatePolicy(e.copyWith(
        brandId: brandId,
        title: title.text.trim(),
        body: body.text.trim(),
        effectiveFrom: effectiveFrom,
        clearEffectiveFrom: effectiveFrom == null,
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar:
          AppBar(title: Text(isEdit ? 'পলিসি সম্পাদনা' : 'নতুন পলিসি')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            value: brandId,
            decoration: _dec('ব্র্যান্ড'),
            items: kBrands
                .map((b) =>
                    DropdownMenuItem(value: b.id, child: Text(b.name)))
                .toList(),
            onChanged: (v) => setState(() => brandId = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: title,
            decoration: _dec('পলিসির শিরোনাম'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: body,
            maxLines: 5,
            decoration: _dec('পলিসির লেখা (ঐচ্ছিক)',
                'কোম্পানির দেওয়া পলিসি কাগজ অনুযায়ী লিখুন'),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('কার্যকরের তারিখ'),
            subtitle: Text(effectiveFrom == null
                ? 'তারিখ নেই (ঐচ্ছিক)'
                : Fmt.date(effectiveFrom!)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (effectiveFrom != null)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'তারিখ সরান',
                    onPressed: () =>
                        setState(() => effectiveFrom = null),
                  ),
                const Icon(Icons.calendar_month_outlined),
              ],
            ),
            onTap: _pickEffectiveDate,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!,
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          FilledButton(
              onPressed: _save, child: const Text('সংরক্ষণ করুন')),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
