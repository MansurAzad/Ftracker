import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/ids.dart';
import '../database/app_database.dart';
import '../models/app_user.dart';

/// অ্যাপ লক (PIN) — ডিভাইসে অ্যাপ খুলতে ৪ সংখ্যার পিন লাগবে কি না,
/// তা এই প্রোভাইডার দেখে।
///
/// সংরক্ষণ (v4 থেকে — মাল্টি-ইউজার):
/// - `users` টেবিল — প্রতিটি ব্যবহারকারীর নিজের PIN হ্যাশ ও সল্ট,
///   ভূমিকাসহ (AppUser দেখুন)।
/// - পুরোনো একক PIN (`app_pin_hash` / `app_pin_salt`,
///   SharedPreferences) প্রথমবার লোডে অ্যাডমিন ব্যবহারকারীতে
///   মাইগ্রেট হয় (নিচে load() দেখুন), তারপর পুরোনো কী মুছে
///   দেওয়া হয়। ডাটাবেজ খোলা না গেলে পুরোনো পথেই চলা হয়,
///   যাতে লক আটকে না যায়।
///
/// হ্যাশ পদ্ধতি: সল্ট + ':' + পিন-এর UTF-8 বাইট নিয়ে একটি ছোট
/// deterministic ফোল্ডিং হ্যাশ (FNV-ধাঁচের মিক্সিং, ১০০০ বার
/// পুনরাবৃত্তি) চালিয়ে ৩২ বাইটের ডাইজেস্ট বানানো হয়, তারপর
/// base64-এ রূপান্তর। কোনো নতুন প্যাকেজ লাগে না (dart:convert-ই যথেষ্ট)।
/// ⚠️ এটি SHA-256 নয় — v1.4 পর্যন্ত এই পদ্ধতিই ব্যবহৃত হয়েছে,
/// তাই পুরোনো PIN না ভেঙে একই পদ্ধতি রাখা হয়েছে। মাইগ্রেশনে
/// পুরোনো হ্যাশ ও সল্ট হুবহু কপি হয়, নতুন করে হ্যাশ করা হয় না।
///
/// ⚠️ সীমাবদ্ধতা — এটি শুধু একটি স্থানীয় ডিভাইস লক, ব্যাংক-মানের
/// এনক্রিপশন নয়। ফোনের ফাইল হাতে পাওয়া দৃঢ়প্রতিজ্ঞ কেউ
/// হ্যাশটি ভাঙার চেষ্টা করতে পারে। তাই পিন শুধু কৌতূহলী হাত
/// থেকে অ্যাপটি আটকায়; সংবেদনশীল ডেটার আসল সুরক্ষা হলো
/// ব্যাকআপ শেয়ার করার আগে সতর্ক হওয়া (সেটিংস স্ক্রিনের
/// সতর্কবার্তা দেখুন)।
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

  /// PIN সেট করা আছে কি না (কোনো সক্রিয় ব্যবহারকারীর PIN
  /// থাকলে, বা ডাটাবেজ না খুললে পুরোনো একক PIN থাকলে)।
  bool pinSet = false;

  /// বর্তমান সেশনে আনলক করা আছে কি না।
  /// PIN সেট না থাকলে অ্যাপ সবসময় আনলক ধরা হয়।
  bool unlocked = true;

  /// SharedPreferences থেকে PIN অবস্থা পড়া হয়েছে কি না।
  /// app.dart এই ফ্ল্যাগ দেখে লক স্ক্রিন দেখানোর আগে অপেক্ষা করে,
  /// যাতে ট্যাবগুলো এক ঝলক দেখা না যায়।
  bool loaded = false;

  /// সব ব্যবহারকারী (users টেবিল থেকে লোড করা)।
  List<AppUser> users = [];

  /// বর্তমান সেশনের ব্যবহারকারী — লক স্ক্রিনে যার PIN মেলানো
  /// হয়। একক ব্যবহারকারী থাকলে সেটিই বর্তমান ব্যবহারকারী।
  AppUser? currentUser;

  /// ডাটাবেজ খোলা যায়নি বলে পুরোনো একক PIN-এর ওপর চলা
  /// হচ্ছে কি না (মাইগ্রেশনের ফলব্যাক)।
  bool _legacyPinSet = false;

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

  /// বাইরে থেকে (যেমন ব্যবহারকারী যোগ করার স্ক্রিন থেকে) নতুন
  /// ব্যবহারকারীর PIN হ্যাশ করতে — একই পদ্ধতি, একই ফল।
  static String hashPin(String pin, String salt) => _hashPin(pin, salt);

  /// নতুন ব্যবহারকারীর জন্য এলোমেলো সল্ট।
  static String generateSalt() => _newSalt();

  /// ডিফল্ট বর্তমান ব্যবহারকারী: সক্রিয় অ্যাডমিন, না থাকলে
  /// প্রথম সক্রিয় ব্যবহারকারী, কেউ না থাকলে null।
  static AppUser? _pickDefaultUser(List<AppUser> list) {
    final active = list.where((u) => u.isActive).toList();
    if (active.isEmpty) return null;
    for (final u in active) {
      if (u.role == Role.admin) return u;
    }
    return active.first;
  }

  void _refreshPinState() {
    pinSet = users.any((u) => u.isActive && u.hasPin) || _legacyPinSet;
    if (!pinSet) unlocked = true;
  }

  /// PIN অবস্থা পড়ে — users টেবিল + পুরোনো একক PIN।
  /// পুরোনো একক PIN থাকলে আর users টেবিল খালি থাকলে সেটি
  /// 'অ্যাডমিন' ব্যবহারকারীতে মাইগ্রেট হয় (হ্যাশ ও সল্ট
  /// হুবহু কপি হয়), তারপর পুরোনো কী দুটি মুছে দেওয়া হয়।
  /// ডাটাবেজ খোলা না গেলে পুরোনো পথেই চলা হয়।
  /// PIN সেট না থাকলে unlocked = true; সেট থাকলে unlocked = false
  /// (অ্যাপ খুলে পিন দিয়ে আনলক করতে হবে)।
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final legacyHash = prefs.getString(_hashKey);
    final legacySalt = prefs.getString(_saltKey);
    final hasLegacyPin = legacyHash != null &&
        legacyHash.isNotEmpty &&
        legacySalt != null &&
        legacySalt.isNotEmpty;

    List<AppUser> dbUsers = [];
    var dbOk = false;
    try {
      dbUsers = await AppDatabase.instance.loadUsers();
      dbOk = true;
    } catch (_) {
      dbOk = false;
    }

    if (dbOk) {
      if (hasLegacyPin && dbUsers.isEmpty) {
        // মাইগ্রেশন: পুরোনো একক PIN → অ্যাডমিন ব্যবহারকারী।
        final admin = AppUser(
          id: newId(),
          name: 'অ্যাডমিন',
          role: Role.admin,
          pinHash: legacyHash!,
          pinSalt: legacySalt!,
          createdAt: DateTime.now(),
        );
        try {
          await AppDatabase.instance.saveUser(admin);
          dbUsers = [admin];
          await prefs.remove(_hashKey);
          await prefs.remove(_saltKey);
        } catch (_) {
          // মাইগ্রেশন ব্যর্থ হলে পুরোনো কী থাকে — পরের লোডে
          // আবার চেষ্টা হবে, PIN হারায় না।
        }
      }
      users = dbUsers;
      currentUser = _pickDefaultUser(users);
      _legacyPinSet = false;
    } else {
      // ডাটাবেজ খোলা যায়নি — পুরোনো একক PIN-এর ওপর চলা।
      _legacyPinSet = hasLegacyPin;
    }
    _refreshPinState();
    unlocked = !pinSet;
    loaded = true;
    notifyListeners();
  }

  /// বর্তমান ব্যবহারকারী বদলায় — নতুন ব্যবহারকারীর PIN
  /// থাকলে আবার আনলক করতে হবে, না থাকলে আনলকই থাকে।
  void switchUser(AppUser user) {
    currentUser = user;
    unlocked = !user.hasPin;
    notifyListeners();
  }

  /// [user]-এর PIN মিলিয়ে দেখে। মিললে currentUser = user ও
  /// unlocked = true হয়, true ফেরে; না মিললে (বা ওই
  /// ব্যবহারকারীর PIN না থাকলে) false ফেরে।
  Future<bool> verifyPinFor(AppUser user, String pin) async {
    _validatePin(pin);
    if (!user.hasPin) return false;
    final ok = _hashPin(pin, user.pinSalt) == user.pinHash;
    if (ok) {
      currentUser = user;
      unlocked = true;
      notifyListeners();
    }
    return ok;
  }

  /// পিন মিলিয়ে দেখে — বর্তমান ব্যবহারকারীর PIN, না থাকলে
  /// (ডাটাবেজ না খুললে) পুরোনো একক PIN। মিললে unlocked = true
  /// হয়, true ফেরে; না মিললে (বা PIN সেট না থাকলে) false ফেরে।
  Future<bool> verifyPin(String pin) async {
    _validatePin(pin);
    if (currentUser != null) return verifyPinFor(currentUser!, pin);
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

  /// নতুন PIN সেট করে (প্রথমবার বা পরিবর্তনের দ্বিতীয় ধাপে) —
  /// বর্তমান ব্যবহারকারীর PIN, ব্যবহারকারী না থাকলে নতুন
  /// 'অ্যাডমিন' ব্যবহারকারী তৈরি হয়। নতুন এলোমেলো সল্ট
  /// তৈরি করে হ্যাশ + সল্ট সেভ করে। ডাটাবেজ খোলা না গেলে
  /// পুরোনো SharedPreferences পথে সেভ হয়।
  Future<void> setPin(String pin) async {
    _validatePin(pin);
    final salt = _newSalt();
    final hash = _hashPin(pin, salt);
    var savedToDb = false;
    if (currentUser != null) {
      final updated =
          currentUser!.copyWith(pinHash: hash, pinSalt: salt);
      try {
        await AppDatabase.instance.saveUser(updated);
        users = [
          for (final u in users) u.id == updated.id ? updated : u,
        ];
        currentUser = updated;
        savedToDb = true;
      } catch (_) {
        // নিচে পুরোনো পথে সেভ হবে।
      }
    } else {
      final admin = AppUser(
        id: newId(),
        name: 'অ্যাডমিন',
        role: Role.admin,
        pinHash: hash,
        pinSalt: salt,
        createdAt: DateTime.now(),
      );
      try {
        await AppDatabase.instance.saveUser(admin);
        users = [...users, admin];
        currentUser = admin;
        savedToDb = true;
      } catch (_) {
        // নিচে পুরোনো পথে সেভ হবে।
      }
    }
    if (!savedToDb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_saltKey, salt);
      await prefs.setString(_hashKey, hash);
      _legacyPinSet = true;
    }
    _refreshPinState();
    pinSet = true;
    unlocked = true;
    notifyListeners();
  }

  /// নতুন ব্যবহারকারী তৈরি করে (নাম, ভূমিকা ও PINসহ) —
  /// ব্যবহারকারী পরিচালনার স্ক্রিন থেকে ডাকার জন্য।
  Future<AppUser> createUser({
    required String name,
    required Role role,
    required String pin,
    String? shopId,
  }) async {
    _validatePin(pin);
    final salt = _newSalt();
    final user = AppUser(
      id: newId(),
      name: name,
      role: role,
      pinHash: _hashPin(pin, salt),
      pinSalt: salt,
      shopId: shopId,
      createdAt: DateTime.now(),
    );
    await AppDatabase.instance.saveUser(user);
    users = [...users, user];
    currentUser ??= user;
    _refreshPinState();
    notifyListeners();
    return user;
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

  /// PIN ঠিক থাকলে বর্তমান ব্যবহারকারীর PIN মুছে দেয়, true ফেরে;
  /// PIN ভুল হলে কিছু বদলায় না, false ফেরে। আর কোনো
  /// ব্যবহারকারীর PIN না থাকলে অ্যাপ আনলক অবস্থায় থাকে।
  Future<bool> removePin(String pin) async {
    _validatePin(pin);
    if (!await verifyPin(pin)) return false;
    if (currentUser != null) {
      final updated =
          currentUser!.copyWith(pinHash: '', pinSalt: '');
      try {
        await AppDatabase.instance.saveUser(updated);
      } catch (_) {
        // ডাটাবেজে মুছতে না পারলে PIN থেকেই যায় — সফল
        // বলে চালানো যাবে না, নইলে পরের লোডে আবার
        // PIN চাইবে অথচ ব্যবহারকারী ভাববে PIN নেই।
        return false;
      }
      users = [
        for (final u in users) u.id == updated.id ? updated : u,
      ];
      currentUser = updated;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_hashKey);
    await prefs.remove(_saltKey);
    _legacyPinSet = false;
    _refreshPinState();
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
