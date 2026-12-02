import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/brands.dart';
import '../../data/models/incentive.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/brand_card.dart';
import 'edit_target_screen.dart';

class TargetsScreen extends StatelessWidget {
  const TargetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TrackerProvider>();
    final month = p.selectedMonth;
    final months = p.availableMonths;
    return Scaffold(
      appBar: AppBar(title: const Text('টার্গেট')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- মাস নির্বাচন: আগের মাস / ড্রপডাউন / পরের মাস ----
          Card(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'আগের মাস',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => p.selectMonth(
                        TrackerProvider.addMonths(month, -1)),
                  ),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: months.contains(month) ? month : null,
                        hint: Text(TrackerProvider.monthLabel(month)),
                        isExpanded: true,
                        items: months
                            .map((m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(
                                    TrackerProvider.monthLabel(m),
                                    style: TextStyle(
                                      fontWeight: m == month
                                          ? FontWeight.w800
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ))
                            .toList(),
                        onChanged: (m) {
                          if (m != null) p.selectMonth(m);
                        },
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'পরের মাস',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => p.selectMonth(
                        TrackerProvider.addMonths(month, 1)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'অর্জন বিক্রি থেকে হিসাব হয় — হাতে বদলানো যায় না। '
            'টার্গেট বদলাতে কার্ডে চাপুন।',
            style: TextStyle(color: Colors.grey, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          ...kBrands.map((b) {
            final t = p.targetFor(b.id, month) ??
                BrandTarget(brandId: b.id, month: month);
            return GestureDetector(
              onLongPress: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => EditTargetScreen(brand: b))),
              child: BrandCard(
                brand: b,
                target: t,
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => EditTargetScreen(brand: b))),
              ),
            );
          }),
        ],
      ),
    );
  }
}
