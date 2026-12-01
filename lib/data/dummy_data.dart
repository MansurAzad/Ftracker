import 'models/incentive.dart';
import 'models/installment_sale.dart';
import '../core/constants/brands.dart';

// খালি কাঠামো: কোনো বানানো টাকা/টার্গেট/বিক্রি নেই। ইউজার নিজে যোগ করবেন।
List<BrandTarget> initialTargets() =>
    kBrands.map((b) => BrandTarget(brandId: b.id, month: 'চলতি মাস')).toList();
const initialIncentives = <IncentiveRule>[];
const initialClaims = <Claim>[];
const initialInstallmentSales = <InstallmentSale>[];
