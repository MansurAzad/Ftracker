import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/utils/ids.dart';
import '../../data/models/directory.dart';
import '../../data/providers/tracker_provider.dart';

/// দোকান যোগ / সম্পাদনা করার ফর্ম।
/// দোকান একটি ব্র্যান্ডের সঙ্গে যুক্ত (brandId)।
/// কোনো বানানো মান নেই — সব ব্যবহারকারী লিখবেন।
class AddShopScreen extends StatefulWidget {
  final Shop? existing;
  const AddShopScreen({super.key, this.existing});

  @override
  State<AddShopScreen> createState() => _S();
}

class _S extends State<AddShopScreen> {
  late String brandId;
  final name = TextEditingController();
  final address = TextEditingController();
  final phone = TextEditingController();
  String? error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    brandId = e?.brandId.isNotEmpty == true ? e!.brandId : kBrands.first.id;
    if (e != null) {
      name.text = e.name;
      address.text = e.address;
      phone.text = e.phone;
    }
  }

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    phone.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'দোকানের নাম লিখুন');
      return;
    }
    final p = context.read<TrackerProvider>();
    final e = widget.existing;
    if (e == null) {
      await p.addShop(Shop(
        id: newId(),
        name: name.text.trim(),
        brandId: brandId,
        address: address.text.trim(),
        phone: phone.text.trim(),
        createdAt: DateTime.now(),
      ));
    } else {
      await p.updateShop(e.copyWith(
        name: name.text.trim(),
        brandId: brandId,
        address: address.text.trim(),
        phone: phone.text.trim(),
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'দোকান সম্পাদনা' : 'নতুন দোকান')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: name,
            decoration: _dec('দোকানের নাম'),
          ),
          const SizedBox(height: 12),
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
            controller: address,
            decoration: _dec('ঠিকানা (ঐচ্ছিক)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('মোবাইল নম্বর (ঐচ্ছিক)'),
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
