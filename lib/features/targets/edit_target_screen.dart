import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';

/// টার্গেট এডিট — শুধু নির্বাচিত মাসের টার্গেট (পিস ও টাকা)
/// বদলানো যায়। অর্জন (পিস/টাকা) বিক্রির রেকর্ড থেকে হিসাব
/// হয়, তাই এখানে শুধু লেখা হিসেবে দেখানো হয় — ইনপুট নেই।

class EditTargetScreen extends StatefulWidget {
  final BrandInfo brand;
  const EditTargetScreen({super.key, required this.brand});

  @override
  State<EditTargetScreen> createState() => _S();
}

class _S extends State<EditTargetScreen> {
  final _formKey = GlobalKey<FormState>();
  final targetQty = TextEditingController();
  final targetAmt = TextEditingController();
  late BrandTarget _target;
  late String _month;

  @override
  void initState() {
    super.initState();
    final p = context.read<TrackerProvider>();
    _month = p.selectedMonth;
    _target = p.targetFor(widget.brand.id, _month) ??
        BrandTarget(brandId: widget.brand.id, month: _month);
    targetQty.text =
        _target.targetQty == 0 ? '' : _target.targetQty.toString();
    targetAmt.text = _target.targetAmount == 0
        ? ''
        : _target.targetAmount.toStringAsFixed(0);
  }

  @override
  void dispose() {
    targetQty.dispose();
    targetAmt.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final p = context.read<TrackerProvider>();
    final updated = _target.copyWith(
      targetQty: parseQty(targetQty.text)!,
      targetAmount: parseAmount(targetAmt.text)!,
      month: _month,
    );
    try {
      await p.updateTarget(widget.brand.id, updated);
    } catch (_) {
      // updateTarget ব্যর্থ হলে provider lastDatabaseError বসায়;
      // স্ক্রিনে থাকা অবস্থায় SnackBar-এ দেখানো হয়।
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(p.lastDatabaseError ??
              'ডাটাবেজ খোলা যায়নি — ডেটা সেভ হবে না'),
        ));
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(
                '${widget.brand.name} - টার্গেট এডিট '
                '(${TrackerProvider.monthLabel(_month)})')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: targetQty,
                keyboardType: TextInputType.number,
                validator: (v) => requireNonNegativeQty(v,
                    emptyMessage: 'টার্গেট লিখুন'),
                decoration: const InputDecoration(
                  labelText: 'টার্গেট (পিস)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: targetAmt,
                keyboardType: TextInputType.number,
                validator: (v) => requireNonNegativeAmount(v,
                    emptyMessage: 'টার্গেট টাকা লিখুন'),
                decoration: const InputDecoration(
                  labelText: 'টার্গেট টাকা (৳)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              const Text('অর্জন (বিক্রি থেকে হিসাব করা)',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('অর্জন (পিস)'),
                      trailing: Text(
                        Fmt.qty(_target.achievedQty),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('অর্জিত টাকা'),
                      trailing: Text(
                        Fmt.taka(_target.achievedAmount),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'অর্জন হাতে বদলানো যায় না — বিক্রি যোগ/মুছলে '
                'এটি নিজে থেকেই হিসাব হয়।',
                style: TextStyle(color: Colors.grey, fontSize: 12.5),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _save,
                child: const Text('সংরক্ষণ করুন'),
              ),
            ],
          ),
        ),
      );
}
