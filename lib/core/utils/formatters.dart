import 'package:intl/intl.dart';

class Fmt {
  // বাংলাদেশি টাকার অঙ্ক: পশ্চিমা ৩-অঙ্কের গ্রুপিং (1,935,450)।
  // আগে NumberFormat('#,##,###', 'en_IN') — ভারতীয় লাখ গ্রুপিং
  // (19,35,450) ব্যবহৃত হতো, যা বাংলাদেশি হিসাবে ভুল ছিল।
  static final _n = NumberFormat('#,##0', 'en_BD');

  // বাংলা মাসের নাম — intl-এর 'bn' লোকেল ডেটা ছাড়াই কাজ করে,
  // তাই main.dart-এ আলাদা locale initialise করতে হয় না।
  // দিন ও সাল পশ্চিমা অঙ্কেই থাকে, যেমন অ্যাপের বাকি অংশে।
  static const _bnMonths = [
    'জানু',
    'ফেব্রু',
    'মার্চ',
    'এপ্রি',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টে',
    'অক্টো',
    'নভে',
    'ডিসে',
  ];

  static String taka(num v) => '৳ ${_n.format(v)}';
  static String qty(num v) => _n.format(v);
  static String percent(double v) => '${v.toStringAsFixed(1)}%';

  /// যেমন: 01 ডিসে 2026
  static String date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_bnMonths[d.month - 1]} ${d.year}';

  /// যেমন: "আজ", "৩ দিন বাকি", "৫ দিন পেরিয়ে গেছে"
  static String daysLabel(int days) {
    if (days == 0) return 'আজ';
    if (days > 0) return '$days দিন পেরিয়ে গেছে';
    return '${-days} দিন বাকি';
  }
}
