/// ফর্মগুলোর শেয়ার্ড পার্সিং ও যাচাই।
///
/// নিয়ম: খালি ঘর বা ভুল লেখা কখনোই চুপচাপ ০ ধরে সেভ হয়
/// না — parse* ফাংশনগুলো ভুল ইনপুটে null ফেরত দেয়, আর
/// require* ভ্যালিডেটরগুলো বাংলা ভুল বার্তা ফেরত দেয়
/// (ঠিক থাকলে null)।
///
/// বাংলা সংখ্যা (০-৯) ইংরেজি সংখ্যায় বদলে নেওয়া হয়, যাতে
/// বাংলা কীবোর্ডে লেখা পরিমাণও পড়া যায় (আগে শুধু ক্লেইম
/// ফর্মে এই নিয়ম ছিল, এখন সব ফর্মে একই)।

String _normalizeDigits(String raw) {
  const en = '0123456789';
  const bn = '০১২৩৪৫৬৭৮৯';
  final buf = StringBuffer();
  for (final ch in raw.split('')) {
    final i = bn.indexOf(ch);
    buf.write(i >= 0 ? en[i] : ch);
  }
  return buf.toString();
}

/// টাকার পরিমাণ পড়ে; খালি / সংখ্যা নয় / শুধু ফাঁকা হলে null।
double? parseAmount(String? raw) {
  if (raw == null) return null;
  final text = _normalizeDigits(raw.trim());
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

/// পিসের সংখ্যা পড়ে; খালি / সংখ্যা নয় হলে null।
/// দশমিক থাকলে (যেমন '২.৫') null — পিস পূর্ণসংখ্যাই হতে হয়।
int? parseQty(String? raw) {
  if (raw == null) return null;
  final text = _normalizeDigits(raw.trim());
  if (text.isEmpty) return null;
  return int.tryParse(text);
}

/// ০-এর বেশি টাকা আবশ্যিক — খালি / ভুল / শূন্য / ঋণাত্মক
/// হলে বাংলা ভুল বার্তা, ঠিক থাকলে null।
String? requirePositiveAmount(String? raw,
    {String emptyMessage = 'পরিমাণ লিখুন',
    String invalidMessage = 'সঠিক সংখ্যা লিখুন',
    String nonPositiveMessage = 'পরিমাণ ০-এর বেশি হতে হবে'}) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return emptyMessage;
  final v = parseAmount(raw);
  if (v == null) return invalidMessage;
  if (v <= 0) return nonPositiveMessage;
  return null;
}

/// ০ বা তার বেশি টাকা আবশ্যিক — ০ লেখা যায়, তবে খালি ঘর
/// বা ভুল লেখা বা ঋণাত্মক চলবে না।
String? requireNonNegativeAmount(String? raw,
    {String emptyMessage = 'পরিমাণ লিখুন (০ হলে ০ লিখুন)',
    String invalidMessage = 'সঠিক সংখ্যা লিখুন',
    String negativeMessage = 'ঋণাত্মক সংখ্যা হবে না'}) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return emptyMessage;
  final v = parseAmount(raw);
  if (v == null) return invalidMessage;
  if (v < 0) return negativeMessage;
  return null;
}

/// ০ বা তার বেশি পিস আবশ্যিক।
String? requireNonNegativeQty(String? raw,
    {String emptyMessage = 'সংখ্যা লিখুন',
    String invalidMessage = 'সঠিক সংখ্যা লিখুন',
    String negativeMessage = 'ঋণাত্মক সংখ্যা হবে না'}) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return emptyMessage;
  final v = parseQty(raw);
  if (v == null) return invalidMessage;
  if (v < 0) return negativeMessage;
  return null;
}

/// ০-এর বেশি পিস আবশ্যিক।
String? requirePositiveQty(String? raw,
    {String emptyMessage = 'সংখ্যা লিখুন',
    String invalidMessage = 'সঠিক সংখ্যা লিখুন',
    String nonPositiveMessage = 'সংখ্যা ০-এর বেশি হতে হবে'}) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return emptyMessage;
  final v = parseQty(raw);
  if (v == null) return invalidMessage;
  if (v <= 0) return nonPositiveMessage;
  return null;
}

/// বাংলাদেশি মোবাইল নম্বর: ১১ সংখ্যা, 01 দিয়ে শুরু।
/// '01XXXXXXXXX', '+8801XXXXXXXXX' ও '8801XXXXXXXXX' —
/// তিন রূপই গ্রহণ করে, সবসময় '01XXXXXXXXX' রূপে ফেরত
/// দেয়। বৈধ না হলে null।
String? normalizePhone(String? raw) {
  if (raw == null) return null;
  var digits = _normalizeDigits(raw.trim());
  digits = digits.replaceAll(RegExp(r'[\s\-]'), '');
  if (digits.startsWith('+880')) {
    digits = '0${digits.substring(4)}';
  } else if (digits.startsWith('880')) {
    digits = '0${digits.substring(3)}';
  }
  if (!RegExp(r'^01\d{9}$').hasMatch(digits)) return null;
  return digits;
}

/// মোবাইল নম্বরের ভ্যালিডেটর — খালি থাকলে [required]
/// সত্য না হলে ঠিক আছে; লেখা থাকলে বৈধ বাংলাদেশি নম্বর
/// হতেই হবে।
String? validatePhone(String? raw,
    {bool required = false,
    String emptyMessage = 'মোবাইল নম্বর লিখুন',
    String invalidMessage =
        'সঠিক মোবাইল নম্বর লিখুন (01XXXXXXXXX)'}) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return required ? emptyMessage : null;
  return normalizePhone(raw) == null ? invalidMessage : null;
}
