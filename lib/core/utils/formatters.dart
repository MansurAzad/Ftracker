import 'package:intl/intl.dart';

class Fmt {
  static final _n = NumberFormat('#,##,###', 'en_IN');
  static final _d = DateFormat('dd MMM yyyy', 'en_US');

  static String taka(num v) => '৳ ${_n.format(v)}';
  static String qty(num v) => _n.format(v);
  static String percent(double v) => '${v.toStringAsFixed(1)}%';
  static String date(DateTime d) => _d.format(d);

  /// যেমন: "আজ", "৩ দিন বাকি", "৫ দিন পেরিয়ে গেছে"
  static String daysLabel(int days) {
    if (days == 0) return 'আজ';
    if (days > 0) return '$days দিন পেরিয়ে গেছে';
    return '${-days} দিন বাকি';
  }
}
