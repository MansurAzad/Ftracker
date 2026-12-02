import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:firoza_incentive_tracker/app.dart';
import 'package:firoza_incentive_tracker/data/providers/tracker_provider.dart';
import 'package:firoza_incentive_tracker/data/models/installment_sale.dart';
import 'package:firoza_incentive_tracker/data/models/incentive.dart';
import 'package:firoza_incentive_tracker/data/backup/backup_service.dart';
import 'package:firoza_incentive_tracker/core/utils/formatters.dart';

void main() {
  testWidgets('App loads with dashboard and EMI tab', (t) async {
    await t.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TrackerProvider(),
        child: const FirozaApp(),
      ),
    );
    // ডাটাবেজ লোড শেষ হওয়ার জন্য কয়েকবার পাম্প (টেস্ট পরিবেশে
    // ডাটাবেজ না থাকলে অ্যাপ মেমরি-মোডে চলে যায়)।
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Firoza Enterprise'), findsWidgets);
    expect(find.text('কিস্তি'), findsWidgets);
    expect(find.text('আরও'), findsWidgets);
  });

  test('Installment sale settlement math', () {
    final sale = InstallmentSale(
      id: '1',
      brandId: 'xiaomi',
      partnerId: 'halal_flex',
      customerName: 'Test',
      model: 'Redmi Test',
      saleDate: DateTime(2026, 12, 1),
      cashPrice: 25000,
      downPayment: 5000,
      tenureMonths: 5,
    );
    // ডাউন পেমেন্ট বাদে পার্টনারের পাওনা ২০,০০০
    expect(sale.partnerDue, 20000);
    expect(sale.partnerOutstanding, 20000);
    expect(sale.isSettled, isFalse);
    expect(sale.status(DateTime(2026, 12, 2)),
        SettlementStatus.pending);

    final partial = sale.copyWith(receipts: [
      SettlementReceipt(
          id: 'r1', amount: 12000, date: DateTime(2026, 12, 4)),
    ]);
    expect(partial.partnerReceived, 12000);
    expect(partial.partnerOutstanding, 8000);
    expect(partial.status(DateTime(2026, 12, 5)),
        SettlementStatus.partial);

    final settled = sale.copyWith(receipts: [
      SettlementReceipt(
          id: 'r1', amount: 12000, date: DateTime(2026, 12, 4)),
      SettlementReceipt(
          id: 'r2', amount: 8000, date: DateTime(2026, 12, 11)),
    ]);
    expect(settled.isSettled, isTrue);
    expect(settled.settlementDays, 10);
  });

  test('Overdue only after expected settlement date', () {
    final sale = InstallmentSale(
      id: '2',
      brandId: 'tecno',
      partnerId: 'palmpay',
      customerName: 'Test',
      model: 'Tecno Test',
      saleDate: DateTime(2026, 12, 1),
      cashPrice: 20000,
      downPayment: 3000,
      expectedSettlementDate: DateTime(2026, 12, 10),
    );
    expect(sale.isOverdue(DateTime(2026, 12, 10)), isFalse);
    expect(sale.isOverdue(DateTime(2026, 12, 11)), isTrue);
    expect(sale.status(DateTime(2026, 12, 11)),
        SettlementStatus.overdue);
  });

  test('Backup JSON round-trip and validation', () {
    final data = <String, dynamic>{
      'targets': [
        BrandTarget(brandId: 'vivo', targetQty: 100, achievedQty: 40)
            .toJson(),
      ],
      'incentives': [
        IncentiveRule(
                id: 'i1',
                brandId: 'oppo',
                title: 'Test',
                type: IncentiveType.retailer,
                amountPerUnit: 200)
            .toJson(),
      ],
      'claims': [
        Claim(
                id: 'c1',
                brandId: 'vivo',
                title: 'Claim',
                amount: 5000,
                status: ClaimStatus.pending,
                date: DateTime(2026, 12, 1))
            .toJson(),
      ],
      'installmentSales': <Map<String, dynamic>>[],
    };
    final backup = BackupService.buildBackupJson(data, '1.2.0');
    expect(backup['app'], BackupService.appId);
    expect(BackupService.validateBackup(backup), isNull);
    expect((backup['counts'] as Map)['targets'], 1);

    // মডেল JSON রাউন্ড-ট্রিপ
    final t2 = BrandTarget.fromJson(data['targets'][0]);
    expect(t2.targetQty, 100);
    expect(t2.achievedQty, 40);
    final r2 = IncentiveRule.fromJson(data['incentives'][0]);
    expect(r2.type, IncentiveType.retailer);
    expect(r2.amountPerUnit, 200);
    final c2 = Claim.fromJson(data['claims'][0]);
    expect(c2.status, ClaimStatus.pending);

    // ভুল ফাইল যাচাইয়ে ধরা পড়ে
    expect(BackupService.validateBackup({'app': 'other'}), isNotNull);
    expect(
        BackupService.validateBackup(
            {'app': BackupService.appId, 'backupFormatVersion': 99}),
        isNotNull);
  });

  test('BDT amounts use Bangladeshi (3-digit) grouping', () {
    // ভারতীয় লাখ গ্রুপিং (19,35,450) নয়, বাংলাদেশি গ্রুপিং।
    expect(Fmt.taka(1935450), '৳ 1,935,450');
    expect(Fmt.taka(25000), '৳ 25,000');
    expect(Fmt.qty(1935450), '1,935,450');
    expect(Fmt.qty(100), '100');
    expect(Fmt.percent(12.5), '12.5%');
  });

  test('Dates render with Bengali month names', () {
    expect(Fmt.date(DateTime(2026, 12, 1)), '01 ডিসে 2026');
    expect(Fmt.date(DateTime(2026, 1, 5)), '05 জানু 2026');
    expect(Fmt.daysLabel(0), 'আজ');
    expect(Fmt.daysLabel(-3), '3 দিন বাকি');
    expect(Fmt.daysLabel(5), '5 দিন পেরিয়ে গেছে');
  });
}
