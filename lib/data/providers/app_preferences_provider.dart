import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/app_strings.dart';

/// অ্যাপের চেহারা ও ভাষার পছন্দ — SharedPreferences-এ থাকে,
/// বদলালে [notifyListeners] ডেকে অ্যাপ আবার আঁকে (rebuild)।
///
/// সংরক্ষণ:
/// - `app_language` — 'bn' (বাংলা, ডিফল্ট) বা 'en' (English)।
/// - `app_theme_mode` — 'system' (ডিফল্ট: ফোনের সেটিংস মেনে চলে),
///   'light' বা 'dark'।
/// - টার্গেট-ডেডলাইন রিমাইন্ডার টগলের কী এখানে নেই — সেটি
///   ReminderService.keyTargetDeadlineReminder ('target_deadline_reminder',
///   ডিফল্ট চালু) আর Settings স্ক্রিনে পড়া/লেখা হয়।
class AppPreferencesProvider extends ChangeNotifier {
  AppPreferencesProvider() {
    load();
  }

  static const String keyLanguage = 'app_language';
  static const String keyThemeMode = 'app_theme_mode';

  static const String defaultLanguage = 'bn';
  static const String defaultThemeMode = 'system';

  String _languageCode = defaultLanguage;
  ThemeMode _themeMode = ThemeMode.system;

  /// বর্তমান ভাষার কোড: 'bn' বা 'en'।
  String get languageCode => _languageCode;

  /// বর্তমান থিম মোড (MaterialApp.themeMode-এ সরাসরি বসে)।
  ThemeMode get themeMode => _themeMode;

  /// SharedPreferences থেকে পছন্দ পড়া হয়েছে কি না।
  bool loaded = false;

  /// থিম মোডের সংরক্ষিত স্ট্রিং রূপ ('system'/'light'/'dark') —
  /// Settings স্ক্রিনের SegmentedButton এই মান ব্যবহার করে।
  String get themeModeCode {
    switch (_themeMode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  static ThemeMode _themeModeFromCode(String code) {
    switch (code) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  /// SharedPreferences থেকে ভাষা ও থিম পড়ে। load() idempotent —
  /// main.dart-এ await করা হয়, কনস্ট্রাক্টরেও ডাকা হয়।
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final lang = prefs.getString(keyLanguage);
    if (lang != null && AppStrings.isSupported(lang)) {
      _languageCode = lang;
    }
    _themeMode =
        _themeModeFromCode(prefs.getString(keyThemeMode) ?? defaultThemeMode);
    loaded = true;
    notifyListeners();
  }

  /// ভাষা বদলে সেভ করে; অবৈধ কোড এলে কিছু বদলায় না।
  Future<void> setLanguage(String languageCode) async {
    if (!AppStrings.isSupported(languageCode)) return;
    if (languageCode == _languageCode) return;
    _languageCode = languageCode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyLanguage, languageCode);
  }

  /// থিম মোড বদলে সেভ করে ('system'/'light'/'dark')।
  Future<void> setThemeModeCode(String code) async {
    final mode = _themeModeFromCode(code);
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyThemeMode, themeModeCode);
  }
}
