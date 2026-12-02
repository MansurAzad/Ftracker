import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// অ্যাপ লক (PIN) — ডিভাইসে অ্যাপ খুলতে ৪ সংখ্যার পিন লাগবে কি না,
/// তা এই প্রোভাইডার দেখে।
///
/// সংরক্ষণ (SharedPreferences):
/// - `app_pin_hash` — পিনের হ্যাশ (base64)
/// - `app_pin_salt` — প্রতিটি পিনের জন্য আলাদা এলোমেলো সল্ট (base64)
///
/// হ্যাশ পদ্ধতি: সল্ট + ':' + পিন-এর UTF-8 বাইট নিয়ে একটি ছোট
/// deterministic ফোল্ডিং হ্যাশ (FNV-ধাঁচের মিক্সিং, ১০০০ বার
/// পুনরাবৃত্তি) চালিয়ে ৩২ বাইটের ডাইজেস্ট বানানো হয়, তারপর
/// base64-এ রূপান্তর। কোনো নতুন প্যাকেজ লাগে না (dart:convert-ই যথেষ্ট)।
///
/// ⚠️ সীমাবদ্ধতা — এটি শুধু একটি স্থানীয় ডিভাইস লক, ব্যাংক-মানের
/// এনক্রিপশন নয়। ফোনের ফাইল হাতে পাওয়া দৃঢ়প্রতিজ্ঞ কেউ
/// SharedPreferences-এর মান পড়ে হ্যাশটি ভাঙার চেষ্টা করতে পারে।
/// তাই পিন শুধু কৌতূহলী হাত থেকে অ্যাপটি আটকায়; সংবেদনশীল ডেটার
/// আসল সুরক্ষা হলো ব্যাকআপ শেয়ার করার আগে সতর্ক হওয়া
/// (সেটিংস স্ক্রিনের সতর্কবার্তা দেখুন)।
class LockProvider extends ChangeNotifier {
  LockProvider() {
    // প্রথম ফ্রেমের আগেই PIN অবস্থা জানতে main.dart-এ load() await
    // করা হয়; এখানেও ডেকে রাখা হলো যাতে অন্য কোথাও তৈরি হলেও
    // অবস্থা নিজে থেকেই লোড হয়। load() idempotent — দুবার ডাকলেও
    // কোনো ক্ষতি নেই।
    load();
  }

  static const String _hashKey = 'app_pin_hash';
  static const String _saltKey = 'app_pin_salt';

  /// অ্যাপ কতক্ষণ ব্যাকগ্রাউন্ডে থাকলে ফিরে এসে আবার পিন
  /// লাগবে — app.dart-এর lifecycle observer এই মান ব্যবহার
  /// করে (৫ মিনিট)।
  static const Duration autoLockTimeout = Duration(minutes: 5);

  /// PIN সেট করা আছে কি না।
  bool pinSet = false;

  /// বর্তমান সেশনে আনলক করা আছে কি না।
  /// PIN সেট না থাকলে অ্যাপ সবসময় আনলক ধরা হয়।
  bool unlocked = true;

  /// SharedPreferences থেকে PIN অবস্থা পড়া হয়েছে কি না।
  /// app.dart এই ফ্ল্যাগ দেখে লক স্ক্রিন দেখানোর আগে অপেক্ষা করে,
  /// যাতে ট্যাবগুলো এক ঝলক দেখা না যায়।
  bool loaded = false;

  /// PIN কি ৪ সংখ্যার? না হলে ArgumentError ছোড়ে।
  static void _validatePin(String pin) {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw ArgumentError('PIN অবশ্যই ঠিক ৪ সংখ্যার হতে হবে।');
    }
  }

  /// সল্ট + পিন থেকে deterministic হ্যাশ (base64)।
  /// SHA-256-এর মতো শক্তিশালী নয় — উপরের সতর্কবার্তা দেখুন।
  static String _hashPin(String pin, String salt) {
    final input = utf8.encode('$salt:$pin');
    // ৩২ বাইটের ডাইজেস্ট: FNV-1a ধাঁচের মিক্সিং, ১০০০ বার ঘুরিয়ে।
    final digest = List<int>.filled(32, 0);
    var h1 = 0x811c9dc5;
    var h2 = 0x01000193;
    for (var round = 0; round < 1000; round++) {
      for (var i = 0; i < input.length; i++) {
        final b = input[i] ^ (round & 0xFF);
        h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
        h2 = ((h2 * 31) ^ b) & 0xFFFFFFFF;
        digest[i % 32] = (digest[i % 32] + h1 + h2 + b) & 0xFF;
      }
      // প্রতি রাউন্ডে ডাইজেস্ট নিজের সঙ্গেই মেশে, যাতে এক রাউন্ডের
      // ফল পরের রাউন্ডের ইনপুটকে প্রভাবিত করে।
      for (var i = 0; i < digest.length; i++) {
        h1 = ((h1 ^ digest[i]) * 0x01000193) & 0xFFFFFFFF;
        digest[i] = (digest[i] ^ (h1 & 0xFF)) & 0xFF;
      }
    }
    return base64Encode(digest);
  }

  static String _newSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  /// SharedPreferences থেকে PIN অবস্থা পড়ে।
  /// PIN সেট না থাকলে unlocked = true; সেট থাকলে unlocked = false
  /// (অ্যাপ খুলে পিন দিয়ে আনলক করতে হবে)।
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final hash = prefs.getString(_hashKey);
    final salt = prefs.getString(_saltKey);
    pinSet = hash != null && hash.isNotEmpty && salt != null;
    unlocked = !pinSet;
    loaded = true;
    notifyListeners();
  }

  /// পিন মিলিয়ে দেখে। মিললে unlocked = true হয়, true ফেরে;
  /// না মিললে (বা PIN সেট না থাকলে) false ফেরে।
  Future<bool> verifyPin(String pin) async {
    _validatePin(pin);
    if (!pinSet) return false;
    final prefs = await SharedPreferences.getInstance();
    final salt = prefs.getString(_saltKey);
    final storedHash = prefs.getString(_hashKey);
    if (salt == null || storedHash == null) return false;
    final ok = _hashPin(pin, salt) == storedHash;
    if (ok) {
      unlocked = true;
      notifyListeners();
    }
    return ok;
  }

  /// নতুন PIN সেট করে (প্রথমবার বা পরিবর্তনের দ্বিতীয় ধাপে)।
  /// নতুন এলোমেলো সল্ট তৈরি করে হ্যাশ + সল্ট সেভ করে।
  Future<void> setPin(String pin) async {
    _validatePin(pin);
    final salt = _newSalt();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_saltKey, salt);
    await prefs.setString(_hashKey, _hashPin(pin, salt));
    pinSet = true;
    unlocked = true;
    notifyListeners();
  }

  /// পুরোনো PIN ঠিক থাকলে নতুন PIN বসায়, true ফেরে;
  /// পুরোনো PIN ভুল হলে কিছু বদলায় না, false ফেরে।
  Future<bool> changePin(String oldPin, String newPin) async {
    _validatePin(oldPin);
    _validatePin(newPin);
    if (!await verifyPin(oldPin)) return false;
    await setPin(newPin);
    return true;
  }

  /// PIN ঠিক থাকলে সংরক্ষিত হ্যাশ ও সল্ট মুছে দেয়, true ফেরে;
  /// PIN ভুল হলে কিছু বদলায় না, false ফেরে।
  Future<bool> removePin(String pin) async {
    _validatePin(pin);
    if (!await verifyPin(pin)) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_hashKey);
    await prefs.remove(_saltKey);
    pinSet = false;
    unlocked = true;
    notifyListeners();
    return true;
  }

  /// অ্যাপ লক করে — পরের বার খুলতে আবার পিন লাগবে।
  void lock() {
    if (!pinSet) return;
    unlocked = false;
    notifyListeners();
  }
}
