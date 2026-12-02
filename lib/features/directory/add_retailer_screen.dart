import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/ids.dart';
import '../../data/models/directory.dart';
import '../../data/providers/tracker_provider.dart';

/// রিটেইলার যোগ / সম্পাদনা করার ফর্ম।
/// রিটেইলার: দোকান থেকে মোবাইল নিয়ে বিক্রি করা খুচরা
/// বিক্রেতা — রিটেইলার-চ্যানেলের ইনসেনটিভের হিসাবের জন্য।
/// shop: রিটেইলারের নিজের দোকানের নাম (লেখা মান)।
class AddRetailerScreen extends StatefulWidget {
  final Retailer? existing;
  const AddRetailerScreen({super.key, this.existing});

  @override
  State<AddRetailerScreen> createState() => _S();
}

class _S extends State<AddRetailerScreen> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final shop = TextEditingController();
  final area = TextEditingController();
  String? error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      name.text = e.name;
      phone.text = e.phone;
      shop.text = e.shop;
      area.text = e.area;
    }
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    shop.dispose();
    area.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'রিটেইলারের নাম লিখুন');
      return;
    }
    final p = context.read<TrackerProvider>();
    final e = widget.existing;
    if (e == null) {
      await p.addRetailer(Retailer(
        id: newId(),
        name: name.text.trim(),
        phone: phone.text.trim(),
        shop: shop.text.trim(),
        area: area.text.trim(),
        createdAt: DateTime.now(),
      ));
    } else {
      await p.updateRetailer(e.copyWith(
        name: name.text.trim(),
        phone: phone.text.trim(),
        shop: shop.text.trim(),
        area: area.text.trim(),
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar:
          AppBar(title: Text(isEdit ? 'রিটেইলার সম্পাদনা' : 'নতুন রিটেইলার')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: name,
            decoration: _dec('রিটেইলারের নাম'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('মোবাইল নম্বর (ঐচ্ছিক)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: shop,
            decoration: _dec('রিটেইলারের দোকানের নাম (ঐচ্ছিক)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: area,
            decoration: _dec('এলাকা (ঐচ্ছিক)'),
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
