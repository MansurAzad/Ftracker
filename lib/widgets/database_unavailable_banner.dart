import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// ডাটাবেজ খোলা যায়নি — এখন অ্যাপ শুধু মেমরিতে চলছে — এই
/// সতর্কতা দেখানোর পুনঃব্যবহারযোগ্য ব্যানার।
///
/// `visible: false` হলে কিছুই দেখায় না (খালি জায়গাও নেয় না)।
/// ড্যাশবোর্ডে বসানোর দায়িত্ব data-core স্ট্রিমের (মার্জ নোট দেখুন);
/// সেটিংস স্ক্রিনে ইতিমধ্যেই ব্যবহার করা হয়েছে।
class DatabaseUnavailableBanner extends StatelessWidget {
  const DatabaseUnavailableBanner({super.key, this.visible = true});

  /// ব্যানারটি দেখাবে কি না — সাধারণত `!trackerProvider.databaseAvailable`।
  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return Container(
      padding: AppSpacing.card,
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(AppSpacing.radius),
        border: Border.all(color: AppColors.danger.withOpacity(0.35)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.danger),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'ডাটাবেজ খোলা যায়নি — এখন যা লিখবেন তা অ্যাপ বন্ধ করলে মুছে যাবে',
              style: TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
