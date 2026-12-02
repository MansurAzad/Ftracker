import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/brands.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/search.dart';
import '../../data/models/stock.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/search_field.dart';

/// ক্রেতাদের তালিকা — বিক্রি থেকে স্বয়ংক্রিয়ভাবে তৈরি।
/// এখানে ক্রেতা হাতে যোগ/সম্পাদনা করা যায় না; ক্রেতা
/// তৈরি হয় বিক্রির সময় (কিস্তি বা নগদ)।
/// প্রতিটি ক্রেতার বিক্রির সংখ্যা কিস্তি-বিক্রি ও নগদ
/// বিক্রি — দুটো মিলিয়ে গোনা হয়। একাধিক বিক্রি থাকলে
/// ক্রেতাকে "রিপিট ক্রেতা" চিহ্ন দিয়ে দেখানো হয়।
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _S();
}

class _S extends State<CustomersScreen> {
  String _query = '';
  bool _repeatOnly = false;

  String _normPhone(String phone) =>
      phone.replaceAll(RegExp(r'[\s\-()]'), '').trim();

  bool _sameCustomer(String name, String phone, Customer c) {
    final p1 = _normPhone(phone);
    final p2 = _normPhone(c.phone);
    if (p1.isNotEmpty && p1 == p2) return true;
    if (p1.isEmpty || p2.isEmpty) {
      return name.trim().toLowerCase() == c.name.trim().toLowerCase();
    }
    return false;
  }

  int _saleCount(TrackerProvider p, Customer c) {
    final emi = p.installmentSales
        .where((s) => _sameCustomer(s.customerName, s.customerPhone, c))
        .length;
    final cash = p.salesRecords
        .where((s) => _sameCustomer(s.customerName, s.customerPhone, c))
        .length;
    return emi + cash;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final repeatIds = p.repeatCustomers.map((c) => c.id).toSet();
    final list = p.customers
        .where((c) => matchesCustomerQuery(c.name, c.phone, _query))
        .where((c) => !_repeatOnly || repeatIds.contains(c.id))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('ক্রেতা')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SearchField(
            hintText: 'ক্রেতার নাম বা মোবাইল নম্বর দিয়ে খুঁজুন',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilterChip(
                label: Text('রিপিট ক্রেতা (${repeatIds.length})'),
                selected: _repeatOnly,
                onSelected: (v) => setState(() => _repeatOnly = v),
              ),
              const SizedBox(width: 8),
              Text(
                'মোট ${p.customers.length} জন ক্রেতা',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (p.customers.isEmpty)
            const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'এখনো কোনো ক্রেতা নেই',
                subtitle: 'বিক্রি যোগ করলে ক্রেতা এখানে স্বয়ংক্রিয়ভাবে '
                    'আসবে — আলাদা করে ক্রেতা যোগ করতে হয় না।',
                icon: Icons.people_outlined,
              ),
            )
          else if (list.isEmpty)
            const SizedBox(
              height: 240,
              child: EmptyState(
                title: 'এই খোঁজায় কোনো ক্রেতা নেই',
                subtitle: 'অন্য নাম বা নম্বর দিয়ে খুঁজে দেখুন',
                icon: Icons.search_off_outlined,
              ),
            )
          else
            ...list.map((c) {
              final count = _saleCount(p, c);
              final isRepeat = repeatIds.contains(c.id);
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      c.name.isEmpty ? '?' : c.name.trim()[0],
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text(c.name)),
                      if (isRepeat)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.successSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'রিপিট ক্রেতা',
                            style: TextStyle(
                              color: AppColors.success,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                      c.phone.isEmpty ? 'মোবাইল নম্বর নেই' : c.phone),
                  trailing: Text(
                    '$countটি বিক্রি',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomerDetailScreen(customer: c),
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// একজন ক্রেতার বিস্তারিত: পরিচয় ও তার সব বিক্রি
/// (কিস্তি + নগদ) — নতুনেরটা আগে।
/// নগদ বিক্রি customerId দিয়ে (salesForCustomer) ও
/// নাম/ফোন মিলিয়ে — দুভাবেই খোঁজা হয়, যাতে পুরোনো
/// (customerId ছাড়া) বিক্রিও বাদ না যায়।
class CustomerDetailScreen extends StatelessWidget {
  final Customer customer;
  const CustomerDetailScreen({super.key, required this.customer});

  String _normPhone(String phone) =>
      phone.replaceAll(RegExp(r'[\s\-()]'), '').trim();

  bool _sameCustomer(String name, String phone) {
    final p1 = _normPhone(phone);
    final p2 = _normPhone(customer.phone);
    if (p1.isNotEmpty && p1 == p2) return true;
    if (p1.isEmpty || p2.isEmpty) {
      return name.trim().toLowerCase() ==
          customer.name.trim().toLowerCase();
    }
    return false;
  }

  String _brandName(String brandId) {
    final found = kBrands.where((b) => b.id == brandId);
    return found.isEmpty ? brandId.toUpperCase() : found.first.nameBn;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final isRepeat = p.repeatCustomers.any((c) => c.id == customer.id);
    final emiSales = p.installmentSales
        .where((s) => _sameCustomer(s.customerName, s.customerPhone))
        .toList();
    // customerId দিয়ে যুক্ত বিক্রি + নাম/ফোন মিলিয়ে পাওয়া
    // বিক্রি — id দিয়ে ডুপ্লিকেট সরিয়ে একসঙ্গে।
    final byId = p.salesForCustomer(customer.id);
    final byNamePhone = p.salesRecords
        .where((s) => _sameCustomer(s.customerName, s.customerPhone))
        .toList();
    final cashById = <String, SaleRecord>{};
    for (final s in [...byId, ...byNamePhone]) {
      cashById[s.id] = s;
    }
    final cashSales = cashById.values.toList()
      ..sort((a, b) => b.saleDate.compareTo(a.saleDate));
    final totalSpent = emiSales.fold<double>(0, (s, e) => s + e.totalPrice) +
        cashSales.fold<double>(0, (s, e) => s + e.totalPrice);

    return Scaffold(
      appBar: AppBar(title: Text(customer.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isRepeat)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Chip(
                        label: Text('রিপিট ক্রেতা'),
                        avatar: Icon(Icons.repeat, size: 16),
                      ),
                    ),
                  _row('মোবাইল',
                      customer.phone.isEmpty ? 'নেই' : customer.phone),
                  if (customer.nid.isNotEmpty)
                    _row('এনআইডি', customer.nid),
                  _row('প্রথম বিক্রি', Fmt.date(customer.createdAt)),
                  _row('মোট বিক্রি',
                      '${emiSales.length + cashSales.length}টি '
                      '(কিস্তি ${emiSales.length}টি, নগদ ${cashSales.length}টি)'),
                  _row('মোট কেনাকাটা', Fmt.taka(totalSpent)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('কিস্তিতে বিক্রি',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          if (emiSales.isEmpty)
            const Text('কিস্তিতে কোনো বিক্রি নেই',
                style: TextStyle(color: AppColors.textSecondary))
          else
            ...emiSales.map((s) => Card(
                  child: ListTile(
                    title: Text('${_brandName(s.brandId)} • ${s.model}'),
                    subtitle: Text(
                      '${Fmt.date(s.saleDate)} • ${s.status().labelBn}'
                      '${s.imei.isNotEmpty ? '\nIMEI: ${s.imei}' : ''}',
                    ),
                    isThreeLine: s.imei.isNotEmpty,
                    trailing: Text(Fmt.taka(s.totalPrice),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700)),
                  ),
                )),
          const SizedBox(height: 16),
          const Text('নগদে বিক্রি',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          if (cashSales.isEmpty)
            const Text('নগদে কোনো বিক্রি নেই',
                style: TextStyle(color: AppColors.textSecondary))
          else
            ...cashSales.map((s) => Card(
                  child: ListTile(
                    title: Text('${_brandName(s.brandId)} • ${s.model}'),
                    subtitle: Text(
                      '${Fmt.date(s.saleDate)}'
                      '${s.imei.isNotEmpty ? '\nIMEI: ${s.imei}' : ''}',
                    ),
                    isThreeLine: s.imei.isNotEmpty,
                    trailing: Text(Fmt.taka(s.totalPrice),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700)),
                  ),
                )),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label,
                style:
                    const TextStyle(color: AppColors.textSecondary)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
