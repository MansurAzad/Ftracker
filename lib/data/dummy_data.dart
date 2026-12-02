import 'package:intl/intl.dart';

import 'models/incentive.dart';
import 'models/installment_sale.dart';
import '../core/constants/brands.dart';

/// মাসের ফরম্যাট 'yyyy-MM', যেমন '2026-12'।
String _currentMonth() => DateFormat('yyyy-MM').format(DateTime.now());

// খালি কাঠামো: কোনো বানানো টাকা/টার্গেট/বিক্রি নেই। ইউজার নিজে যোগ করবেন।
List<BrandTarget> initialTargets() =>
    kBrands.map((b) => BrandTarget(brandId: b.id, month: _currentMonth())).toList();
const initialIncentives = <IncentiveRule>[];
const initialClaims = <Claim>[];
const initialInstallmentSales = <InstallmentSale>[];
