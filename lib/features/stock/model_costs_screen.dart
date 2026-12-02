// মডেলের ডিফল্ট ক্রয়মূল্যের তালিকা — স্টক স্ক্রিন থেকে খোলা
// যায়। ডিফল্ট দাম শুধু স্টকে তোলার সময় কেনা দামের ঘরে
// নিজে থেকে বসানোর জন্য; লাভের হিসাবে এটি কখনো বসে না
// (profit_calc.dart / tracker_provider.modelDefaultCost
// দেখুন)। যোগ/এডিট/মুছা — সবই saveModelCost /
// removeModelCost দিয়ে হয়।
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../data/models/model_cost.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';

/// মডেলের ডিফল্ট ক্রয়মূল্যের তালিকা ও পরিচালনা।
class ModelCostsScreen extends StatelessWidget {
  const ModelCostsScreen({super.key});

  String _brandName(String brandId) => kBrands
      .firstWhere((b) => b.id == brandId, orElse: () => kBrands.first)
      .name;

  Future<void> _showEditDialog(
      BuildContext context, ModelCost? existing) async {
    final p = context.read<TrackerProvider>();
    var brandId = existing?.brandId ?? 'xiaomi';
    final model = TextEditingController(text: existing?.model ?? '');
    final cost = TextEditingController(
        text: existing == null
            ? ''
            : (existing.defaultCost.truncateToDouble() ==
                    existing.defaultCost
                ? existing.defaultCost.toInt().toString()
                : existing.defaultCost.toString()));
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          title: Text(existing == null
              ? 'ডিফল্ট ক্রয়মূল্য যোগ করুন'
              : 'ডিফল্ট ক্রয়মূল্য বদলান'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: brandId,
                decoration: const InputDecoration(
                  labelText: 'ব্র্যান্ড',
                  border: OutlineInputBorder(),
                ),
                items: kBrands
                    .map((b) => DropdownMenuItem(
                        value: b.id, child: Text(b.name)))
                    .toList(),
                onChanged: (v) =>
                    setDialogState(() => brandId = v!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: model,
                decoration: const InputDecoration(
                  labelText: 'মডেল',
                  hintText: 'যেমন: Redmi Note 13',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'ডিফল্ট ক্রয়মূল্য (৳)',
                  border: const OutlineInputBorder(),
                  errorText: error,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'এই দাম স্টকে তোলার সময় কেনা দামের ঘরে নিজে '
                'থেকে বসে যাবে — তখন বদলানোও যাবে। লাভের '
                'হিসাবে এই দাম বসে না।',
                style: TextStyle(
                    color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dCtx),
                child: const Text('বাতিল')),
            FilledButton(
              onPressed: () async {
                if (model.text.trim().isEmpty) {
                  setDialogState(() => error = 'মোবাইলের মডেল লিখুন');
                  return;
                }
                final err = requirePositiveAmount(cost.text,
                    emptyMessage: 'ক্রয়মূল্য লিখুন',
                    invalidMessage: 'ক্রয়মূল্যে শুধু সংখ্যা লিখুন',
                    nonPositiveMessage:
                        'ক্রয়মূল্য ০-এর বেশি হতে হবে');
                if (err != null) {
                  setDialogState(() => error = err);
                  return;
                }
                final newBrand = brandId;
                final newModel = model.text.trim();
                final newCost = parseAmount(cost.text)!;
                await p.saveModelCost(newBrand, newModel, newCost);
                // ব্র্যান্ড/মডেল বদলে এডিট করলে পুরোনো জোড়াটি
                // আলাদা এন্ট্রি হিসেবে থেকে যেত — তাই পুরোনোটি
                // মুছে দেওয়া হয় (নতুন জোড়া আগেই সেভ হয়েছে)।
                if (existing != null &&
                    (existing.brandId != newBrand ||
                        existing.model != newModel)) {
                  await p.removeModelCost(existing.id);
                }
                if (dCtx.mounted) Navigator.pop(dCtx);
              },
              child: const Text('সংরক্ষণ করুন'),
            ),
          ],
        ),
      ),
    );
    model.dispose();
    cost.dispose();
  }

  Future<void> _confirmDelete(
      BuildContext context, ModelCost entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ডিফল্ট ক্রয়মূল্য মুছে ফেলবেন?'),
        content: Text(
            '${_brandName(entry.brandId)} ${entry.model}-এর ডিফল্ট '
            'ক্রয়মূল্য (${Fmt.taka(entry.defaultCost)}) মুছে যাবে। '
            'স্টকে তোলার সময় আর নিজে থেকে বসবে না।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('না')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<TrackerProvider>().removeModelCost(entry.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final costs = [...p.modelCosts]
      ..sort((a, b) {
        final byBrand =
            _brandName(a.brandId).compareTo(_brandName(b.brandId));
        if (byBrand != 0) return byBrand;
        return a.model.toLowerCase().compareTo(b.model.toLowerCase());
      });

    return Scaffold(
      appBar: AppBar(title: const Text('মডেলের ডিফল্ট ক্রয়মূল্য')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showEditDialog(context, null),
        icon: const Icon(Icons.add),
        label: const Text('নতুন ডিফল্ট দাম'),
      ),
      body: costs.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: EmptyState(
                title: 'এখনো কোনো মডেলের ডিফল্ট ক্রয়মূল্য দেওয়া হয়নি',
                subtitle: 'মডেলের ডিফল্ট ক্রয়মূল্য দিলে স্টকে তোলার '
                    'সময় কেনা দামের ঘরে সেটি নিজে থেকে বসে যাবে — '
                    'বদলানোও যাবে।',
                icon: Icons.price_change_outlined,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'স্টকে তোলার সময় এই দাম কেনা দামের ঘরে নিজে '
                  'থেকে বসে — লাভের হিসাবে এই দাম বসে না।',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ...costs.map((entry) {
                  final brand = kBrands.firstWhere(
                    (b) => b.id == entry.brandId,
                    orElse: () => kBrands.first,
                  );
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: brand.color,
                        child: Text(brand.name[0],
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                      title: Text(entry.model,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          '${brand.name} • ডিফল্ট ক্রয়মূল্য: ${Fmt.taka(entry.defaultCost)}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'বদলান',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () =>
                                _showEditDialog(context, entry),
                          ),
                          IconButton(
                            tooltip: 'মুছুন',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () =>
                                _confirmDelete(context, entry),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 80),
              ],
            ),
    );
  }
}
