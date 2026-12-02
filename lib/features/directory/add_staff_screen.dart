import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/ids.dart';
import '../../data/models/directory.dart';
import '../../data/providers/tracker_provider.dart';

/// স্টাফ যোগ / সম্পাদনা করার ফর্ম।
/// স্টাফ একটি দোকানের সঙ্গে যুক্ত (shopId); পদবি (role)
/// ব্যবহারকারীর লেখা — যেমন ম্যানেজার / সেলসম্যান।
/// দোকান না থাকলে স্টাফ দোকান ছাড়াই রাখা যায়।
class AddStaffScreen extends StatefulWidget {
  final StaffMember? existing;
  const AddStaffScreen({super.key, this.existing});

  @override
  State<AddStaffScreen> createState() => _S();
}

class _S extends State<AddStaffScreen> {
  String? shopId;
  final name = TextEditingController();
  final phone = TextEditingController();
  final role = TextEditingController();
  String? error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      shopId = e.shopId.isEmpty ? null : e.shopId;
      name.text = e.name;
      phone.text = e.phone;
      role.text = e.role;
    }
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    role.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'স্টাফের নাম লিখুন');
      return;
    }
    final p = context.read<TrackerProvider>();
    final e = widget.existing;
    if (e == null) {
      await p.addStaff(StaffMember(
        id: newId(),
        name: name.text.trim(),
        phone: phone.text.trim(),
        shopId: shopId ?? '',
        role: role.text.trim(),
        createdAt: DateTime.now(),
      ));
    } else {
      await p.updateStaff(e.copyWith(
        name: name.text.trim(),
        phone: phone.text.trim(),
        shopId: shopId ?? '',
        role: role.text.trim(),
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'স্টাফ সম্পাদনা' : 'নতুন স্টাফ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: name,
            decoration: _dec('স্টাফের নাম'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('মোবাইল নম্বর (ঐচ্ছিক)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: role,
            decoration: _dec('পদবি (ঐচ্ছিক)', 'যেমন: ম্যানেজার / সেলসম্যান'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: shopId,
            decoration: _dec('দোকান (ঐচ্ছিক)'),
            items: [
              const DropdownMenuItem<String>(
                  value: null, child: Text('কোনো দোকান নয়')),
              ...p.shops.map((s) => DropdownMenuItem<String>(
                  value: s.id, child: Text(s.name))),
            ],
            onChanged: (v) => setState(() => shopId = v),
          ),
          if (p.shops.isEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'এখনো কোনো দোকান যোগ হয়নি — দোকান যোগ করলে এখান '
              'থেকে বাছা যাবে।',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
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
