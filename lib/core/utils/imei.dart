// IMEI যাচাই — স্টক-ইন, বিক্রি ও কিস্তি-বিক্রি — সব জায়গায়
// একই নিয়ম: IMEI ঠিক ১৫ সংখ্যার হতে হয়, শুধু সংখ্যা।

/// ঠিক ১৫টি সংখ্যা (digits only) হলেই বৈধ।
bool isValidImei(String imei) {
  final v = imei.trim();
  if (v.length != 15) return false;
  for (var i = 0; i < v.length; i++) {
    final c = v.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) return false;
  }
  return true;
}

/// IMEI-তে সমস্যা থাকলে বাংলা ভুল বার্তা, ঠিক থাকলে null।
/// [required] সত্য হলে খালি IMEI-ও ভুল; মিথ্যা হলে খালি
/// IMEI গ্রহণযোগ্য (ঐচ্ছিক ঘরের জন্য)।
String? imeiError(String imei, {bool required = false}) {
  final v = imei.trim();
  if (v.isEmpty) {
    return required ? 'IMEI লিখুন (১৫ সংখ্যা)' : null;
  }
  if (v.length != 15) {
    return 'IMEI ঠিক ১৫ সংখ্যার হতে হবে (এখন ${v.length} সংখ্যা)';
  }
  for (var i = 0; i < v.length; i++) {
    final c = v.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) {
      return 'IMEI-তে শুধু সংখ্যা (০–৯) থাকতে হবে';
    }
  }
  return null;
}

/// IMEI তালিকায় আগেই আছে কি না — খালি জায়গা (space) ও
/// বড়/ছোট হাতের পার্থক্য উপেক্ষা করে তুলনা করা হয়।
/// খালি IMEI কখনোই "আগে আছে" ধরা হয় না।
bool imeiExists(String imei, List<String> existingImeis) {
  final v = imei.trim();
  if (v.isEmpty) return false;
  return existingImeis.any((e) => e.trim() == v);
}
