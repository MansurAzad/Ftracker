// প্রোভাইডারের যে সদস্যগুলো এই স্ক্রিনের দরকার (শেয়ার্ড কন্ট্রাক্ট):
//   provider.stockItems (List<StockItem>)
//   provider.salesRecords (List<SaleRecord>) — বিক্রির সঙ্গে যুক্ত কি না দেখতে
//   provider.removeStockItem(String id)
//   provider.addStockItem(StockItem)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/stat_card.dart';
import '../sales/sale_profit_box.dart';
import 'add_stock_screen.dart';
import 'model_costs_screen.dart';

/// স্টক তালিকা — ব্র্যান্ড ও অবস্থা অনুযায়ী ফিল্টার, মডেল/IMEI
/// দিয়ে খোঁজা, ওপরে ব্র্যান্ড/মডেলভিত্তিক লাইভ স্টক সংখ্যা।
/// কোনো আইটেমে ট্যাপ করলে বিস্তারিত দেখা যায় ও (বিক্রি হয়ে
/// থাকলে) ফেরত হিসেবে চিহ্নিত করা যায়।
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _S();
}

class _S extends State<StockScreen> {
  String brandFilter = 'all';
  String statusFilter = 'all';
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String _brandName(String brandId) => kBrands
      .firstWhere((b) => b.id == brandId, orElse: () => kBrands.first)
      .name;

  bool _match(StockItem item) {
    if (brandFilter != 'all' && item.brandId != brandFilter) return false;
    switch (statusFilter) {
      case 'inStock':
        if (item.status != StockStatus.inStock) return false;
        break;
      case 'sold':
        if (item.status != StockStatus.sold) return false;
        break;
      case 'returned':
        if (item.status != StockStatus.returned) return false;
        break;
    }
    final q = search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return item.model.toLowerCase().contains(q) ||
        item.imei.toLowerCase().contains(q);
  }

  /// এই স্টক আইটেমের সঙ্গে এখনো কোনো বিক্রির রেকর্ড যুক্ত
  /// আছে কি না (বিক্রির রেকর্ডে stockItemId বা StockItem-এর
  /// saleId দিয়ে মিলিয়ে দেখা হয়)।
  bool _hasLinkedSale(TrackerProvider p, StockItem item) =>
      p.salesRecords.any((s) =>
          s.stockItemId == item.id ||
          (item.saleId != null && s.id == item.saleId));

  /// ফেরত হিসেবে চিহ্নিত করা — শুধু বিক্রি হয়ে যাওয়া আইটেমের
  /// জন্য, আর তখনই যখন তার সঙ্গে আর কোনো বিক্রির রেকর্ড যুক্ত
  /// নেই (বিক্রি থাকলে আগে বিক্রিটি মুছতে হয়)।
  ///
  /// অবস্থা বদলানো হয় `updateStockItem` দিয়ে (replace semantics)।
  Future<void> _markReturned(TrackerProvider p, StockItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ফেরত হিসেবে চিহ্নিত করবেন?'),
        content: Text(
            '${item.model} (${item.imei}) ফেরত এসেছে বলে চিহ্নিত হবে। '
            'এতে বিক্রির রেকর্ডে কিছু বদলাবে না — শুধু স্টকের '
            'অবস্থা বদলাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('না')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('ফেরত চিহ্নিত করুন')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final updated = item.copyWith(
        status: StockStatus.returned, clearSaleId: true);
    await p.updateStockItem(updated);
    if (mounted) Navigator.pop(context);
  }

  void _showDetail(TrackerProvider p, StockItem item) {
    // ডায়ালগটি প্রোভাইডার দেখে (watch) — ক্রয়মূল্য বদলালে
    // notifyListeners-এ ডায়ালগের ভেতরের দামও আবার আঁকা হয়।
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final pw = dialogContext.watch<TrackerProvider>();
        final found =
            pw.stockItems.where((e) => e.id == item.id).toList();
        final cur = found.isEmpty ? item : found.first;
        final linkedSale = _hasLinkedSale(pw, cur);
        final canReturn =
            cur.status == StockStatus.sold && !linkedSale;
        return AlertDialog(
        title: Text(cur.model),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _row('ব্র্যান্ড', _brandName(cur.brandId)),
              _row('IMEI', cur.imei),
              _row('কেনা দাম',
                  cur.cost > 0 ? Fmt.taka(cur.cost) : 'অজানা'),
              if (cur.supplier.isNotEmpty)
                _row('সরবরাহকারী', cur.supplier),
              _row('স্টকে ঢুকেছে', Fmt.date(cur.stockInDate)),
              _row('অবস্থা', cur.status.labelBn),
              if (cur.saleId != null && cur.saleId!.isNotEmpty)
                _row('বিক্রির আইডি', cur.saleId!),
              const SizedBox(height: 12),
              if (cur.status == StockStatus.sold) ...[
                const Text(
                  'বিক্রি হয়ে যাওয়া ফোন ফেরত নিতে হলে আগে তার '
                  'বিক্রিটি মুছতে হয় (বিক্রি তালিকা থেকে)। বিক্রি '
                  'মোছার পর এখানে ফেরত হিসেবে চিহ্নিত করা যাবে। '
                  'ফেরত চিহ্নিত করলে বিক্রির রেকর্ডে কিছু বদলায় '
                  'না — শুধু স্টকের অবস্থা বদলায়।',
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
                if (linkedSale) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'এই ফোনের সঙ্গে এখনো একটি বিক্রির রেকর্ড যুক্ত '
                    'আছে — তাই এখন ফেরত চিহ্নিত করা যাবে না।',
                    style: TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                        fontSize: 12),
                  ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => showEditStockCostDialog(dialogContext, cur),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('ক্রয়মূল্য বদলান'),
          ),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('বন্ধ করুন')),
          if (canReturn)
            FilledButton(
              onPressed: () => _markReturned(pw, cur),
              child: const Text('ফেরত হিসেবে চিহ্নিত করুন'),
            ),
        ],
        );
      },
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.textSecondary)),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final items = p.stockItems.where(_match).toList();
    final inStock =
        p.stockItems.where((e) => e.status == StockStatus.inStock).length;
    final sold =
        p.stockItems.where((e) => e.status == StockStatus.sold).length;
    final returned =
        p.stockItems.where((e) => e.status == StockStatus.returned).length;

    return Scaffold(
      appBar: AppBar(title: const Text('স্টক')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddStockScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('নতুন স্টক'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.05,
            children: [
              StatCard(
                title: 'স্টকে আছে',
                value: '$inStock টি',
                icon: Icons.inventory_2_outlined,
                color: Colors.teal,
              ),
              StatCard(
                title: 'বিক্রি হয়েছে',
                value: '$sold টি',
                icon: Icons.sell_outlined,
                color: Colors.green,
              ),
              StatCard(
                title: 'ফেরত এসেছে',
                value: '$returned টি',
                icon: Icons.undo_outlined,
                color: Colors.orange,
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: search,
            decoration: const InputDecoration(
              labelText: 'খুঁজুন — মডেল বা IMEI',
              prefixIcon: Icon(Icons.search_outlined),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          const Text('ব্র্যান্ড',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('all', 'সব (${p.stockItems.length})',
                    brandFilter == 'all', () {
                  setState(() => brandFilter = 'all');
                }),
                ...kBrands.map((b) {
                  final count = p.stockItems
                      .where((e) =>
                          e.brandId == b.id &&
                          e.status == StockStatus.inStock)
                      .length;
                  return _chip(b.id, '${b.name} ($count)',
                      brandFilter == b.id, () {
                    setState(() => brandFilter = b.id);
                  });
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('all', 'সব অবস্থা', statusFilter == 'all', () {
                  setState(() => statusFilter = 'all');
                }),
                _chip('inStock', 'স্টকে আছে', statusFilter == 'inStock',
                    () {
                  setState(() => statusFilter = 'inStock');
                }),
                _chip('sold', 'বিক্রি হয়েছে', statusFilter == 'sold', () {
                  setState(() => statusFilter = 'sold');
                }),
                _chip('returned', 'ফেরত এসেছে',
                    statusFilter == 'returned', () {
                  setState(() => statusFilter = 'returned');
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ModelCostsScreen()),
              ),
              icon: const Icon(Icons.price_change_outlined, size: 18),
              label: const Text('মডেলের ডিফল্ট ক্রয়মূল্য'),
            ),
          ),
          const SizedBox(height: 12),
          if (p.stockItems.isEmpty)
            const SizedBox(
              height: 260,
              child: EmptyState(
                title: 'এখনো কোনো স্টক যোগ হয়নি',
                subtitle: 'দোকানে নতুন মোবাইল ঢুকলে "নতুন স্টক" চেপে '
                    'মডেল, IMEI ও কেনা দামসহ যোগ করুন।',
                icon: Icons.inventory_2_outlined,
              ),
            )
          else if (items.isEmpty)
            const SizedBox(
              height: 200,
              child: EmptyState(
                title: 'এই ফিল্টারে কোনো স্টক নেই',
                subtitle: 'অন্য ব্র্যান্ড, অবস্থা বা খোঁজার শব্দ বেছে দেখুন',
                icon: Icons.filter_alt_outlined,
              ),
            )
          else
            ...items.map((item) {
              final brand = kBrands.firstWhere(
                (b) => b.id == item.brandId,
                orElse: () => kBrands.first,
              );
              final statusColor = switch (item.status) {
                StockStatus.inStock => AppColors.success,
                StockStatus.sold => AppColors.textSecondary,
                StockStatus.returned => AppColors.warning,
              };
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: brand.color,
                    child: Text(brand.name[0],
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold)),
                  ),
                  title: Text(item.model,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      '${brand.name} • IMEI: ${item.imei}\n'
                      'কেনা দাম: ${item.cost > 0 ? Fmt.taka(item.cost) : 'অজানা'} • ${Fmt.date(item.stockInDate)}'),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'ক্রয়মূল্য বদলান',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () =>
                            showEditStockCostDialog(context, item),
                      ),
                      Chip(
                        label: Text(item.status.labelBn,
                            style: const TextStyle(fontSize: 11)),
                        backgroundColor:
                            statusColor.withValues(alpha: 0.12),
                        side: BorderSide.none,
                      ),
                    ],
                  ),
                  onTap: () => _showDetail(p, item),
                ),
              );
            }),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _chip(
      String value, String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}
