import 'package:flutter/material.dart';

import '../core/constants/brands.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../data/models/incentive.dart';

/// ব্র্যান্ডের কার্ড — রঙিন আইকন, অগ্রগতির বার ও টার্গেটের হিসাব।
class BrandCard extends StatelessWidget {
  final BrandInfo brand;
  final BrandTarget target;
  final VoidCallback? onTap;
  const BrandCard(
      {super.key, required this.brand, required this.target, this.onTap});

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
          child: Padding(
            padding: AppSpacing.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: brand.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(brand.name[0],
                          style: TextStyle(
                              color: brand.color,
                              fontWeight: FontWeight.w800,
                              fontSize: 19)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(brand.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                        Text('${brand.nameBn} • ${brand.tagline}',
                            style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Text(Fmt.percent(target.progress * 100),
                      style: TextStyle(
                          color: brand.color,
                          fontWeight: FontWeight.w800,
                          fontSize: 15)),
                ]),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: target.progress,
                  color: brand.color,
                  backgroundColor: brand.color.withValues(alpha: 0.14),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(99),
                ),
                const SizedBox(height: 10),
                Text(
                  'টার্গেট: ${Fmt.qty(target.targetQty)}  •  অর্জন: ${Fmt.qty(target.achievedQty)}  •  বাকি: ${Fmt.qty(target.remainingQty)}',
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      );
}
