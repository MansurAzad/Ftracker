import 'package:flutter/material.dart';
import '../core/constants/brands.dart';
import '../core/constants/finance_partners.dart';
import '../core/utils/formatters.dart';
import '../core/theme/app_theme.dart';
import '../data/models/installment_sale.dart';

Color settlementColor(SettlementStatus s) => switch (s) {
      SettlementStatus.received => AppColors.success,
      SettlementStatus.partial => AppColors.info,
      SettlementStatus.overdue => AppColors.danger,
      SettlementStatus.pending => AppColors.warning,
    };

/// একটি কিস্তি-বিক্রির কার্ড: ডাউন পেমেন্ট, পার্টনারের পাওনা,
/// ব্যাংকে কত এসেছে ও কত বাকি — এক নজরে।
class InstallmentCard extends StatelessWidget {
  final InstallmentSale sale;
  final VoidCallback? onTap;

  const InstallmentCard({super.key, required this.sale, this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = kBrands.firstWhere(
      (b) => b.id == sale.brandId,
      orElse: () => kBrands.first,
    );
    final partner = partnerById(sale.partnerId);
    final status = sale.status();
    final color = settlementColor(status);
    final progress = sale.partnerDue == 0
        ? 1.0
        : (sale.partnerReceived / sale.partnerDue).clamp(0.0, 1.0);

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: brand.color,
                    child: Text(brand.name[0],
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sale.model,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                        Text(
                            '${sale.customerName} • ${partnerNameFor(sale.partnerId, sale.customPartnerName)}',
                            style: const TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(status.labelBn,
                        style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: progress,
                color: partner.color,
                backgroundColor: partner.color.withValues(alpha: .15),
                minHeight: 8,
                borderRadius: BorderRadius.circular(99),
              ),
              const SizedBox(height: 10),
              Text(
                'মোট ${Fmt.taka(sale.totalPrice)} • ডাউন ${Fmt.taka(sale.downPayment)} '
                '• ব্যাংকে এসেছে ${Fmt.taka(sale.partnerReceived)} '
                '• বাকি ${Fmt.taka(sale.partnerOutstanding)}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'বিক্রি: ${Fmt.date(sale.saleDate)} • '
                '${sale.daysSinceSale()} দিন হয়েছে'
                '${sale.expectedSettlementDate != null ? ' • সম্ভাব্য জমা: ${Fmt.date(sale.expectedSettlementDate!)}' : ''}',
                style:
                    const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
