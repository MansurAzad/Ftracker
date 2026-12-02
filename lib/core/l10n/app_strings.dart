// AppStrings — Bengali + English UI strings (P2-6, v1.5.0+6).
//
// TRANSLATED (these labels switch with the ভাষা / Language setting):
// - The 5 bottom-tab labels: Dashboard, Brands, Targets, Installments, More
// - Settings screen: title, Appearance section, Language label,
//   Theme label + System/Light/Dark options, Reminders section heading,
//   the three reminder toggles (overdue settlement, backup, target
//   deadline) and their subtitles, Security (PIN) section heading is NOT
//   translated (see below), the "remember" card heading is NOT translated.
// - Common labels: Save, Cancel, Delete, Search, Back, Add, Share,
//   Loading ("ডেটা লোড হচ্ছে…").
// - Settings dialogs/buttons that live in settings_screen.dart and were
//   cheap to switch: Cancel in the share-warning / restore / remove-PIN
//   dialogs, Share in the share-warning dialog, Restore in the restore
//   dialog, Remove PIN in the remove-PIN dialog.
//
// BENGALI-ONLY (NOT translated — full coverage is NOT done):
// - Every other feature screen: Dashboard, Brands (+ brand detail),
//   Targets, Installments, Incentives, Claims, Reports, Partners,
//   Customers, Shops/Staff/Retailers, Policies, Audit log, Lock screen,
//   More screen — all titles, labels, buttons, empty states and messages.
// - Settings screen body beyond the list above: database/backup/restore
//   descriptions and buttons, PIN setup/change/remove descriptions,
//   the "remember" card body, toasts/snackbars, CSV/share texts,
//   backup file names and the app-version line.
// - Reminder notification titles/bodies (ReminderService), month labels,
//   brand names, currency/number formatting.
// - Any string built with interpolation in a feature screen.
//
// To translate more: add keys here (bn + en), then use
// AppStrings.t(key, prefs.languageCode) at the call site — never
// hard-code a second language inline in a screen.
class AppStrings {
  AppStrings._();

  /// Bengali strings (default language).
  static const Map<String, String> bn = {
    // Bottom tabs
    'tab_dashboard': 'ড্যাশবোর্ড',
    'tab_brands': 'ব্র্যান্ড',
    'tab_targets': 'টার্গেট',
    'tab_installments': 'কিস্তি',
    'tab_more': 'আরও',
    // Settings screen
    'settings_title': 'ডেটা ও ব্যাকআপ',
    'settings_appearance': 'চেহারা ও ভাষা',
    'settings_appearance_sub':
        'ডার্ক মোড আর ভাষা বদলালে পুরো অ্যাপের চেহারা বদলে যাবে।',
    'settings_language': 'ভাষা / Language',
    'settings_language_bn': 'বাংলা',
    'settings_language_en': 'English',
    'settings_theme': 'থিম',
    'settings_theme_system': 'সিস্টেম',
    'settings_theme_light': 'হালকা',
    'settings_theme_dark': 'গাঢ়',
    'settings_reminders': 'রিমাইন্ডার (নোটিফিকেশন)',
    'settings_reminder_overdue': 'বকেয়া সেটেলমেন্টের সতর্কবার্তা',
    'settings_reminder_overdue_sub':
        'সময় পেরিয়ে যাওয়া সেটেলমেন্ট থাকলে অ্যাপ চালু হলে জানাবে।',
    'settings_reminder_backup': 'ব্যাকআপের মনে করিয়ে দেওয়া',
    'settings_reminder_backup_sub':
        '৭ দিন বা তার বেশি ব্যাকআপ না নিলে মনে করিয়ে দেবে।',
    'settings_reminder_target': 'টার্গেটের সময়সীমার মনে করিয়ে দেওয়া',
    'settings_reminder_target_sub':
        'মাস শেষ হতে ৩ দিন বা কম বাকি থাকলে আর টার্গেট বাকি থাকলে জানাবে।',
    // Common labels
    'common_save': 'সেভ করুন',
    'common_cancel': 'বাতিল',
    'common_delete': 'মুছুন',
    'common_search': 'খুঁজুন',
    'common_back': 'ফিরে যান',
    'common_add': 'যোগ করুন',
    'common_share': 'শেয়ার করুন',
    'common_restore': 'রিস্টোর করুন',
    'common_remove_pin': 'PIN সরান',
    'loading_data': 'ডেটা লোড হচ্ছে…',
  };

  /// English strings — same keys as [bn]; a missing key falls back to Bengali.
  static const Map<String, String> en = {
    // Bottom tabs
    'tab_dashboard': 'Dashboard',
    'tab_brands': 'Brands',
    'tab_targets': 'Targets',
    'tab_installments': 'Installments',
    'tab_more': 'More',
    // Settings screen
    'settings_title': 'Data & Backup',
    'settings_appearance': 'Appearance & Language',
    'settings_appearance_sub':
        'Dark mode and language change how the whole app looks.',
    'settings_language': 'ভাষা / Language',
    'settings_language_bn': 'বাংলা',
    'settings_language_en': 'English',
    'settings_theme': 'Theme',
    'settings_theme_system': 'System',
    'settings_theme_light': 'Light',
    'settings_theme_dark': 'Dark',
    'settings_reminders': 'Reminders (Notifications)',
    'settings_reminder_overdue': 'Overdue settlement alerts',
    'settings_reminder_overdue_sub':
        'Warns on app launch when a settlement is overdue.',
    'settings_reminder_backup': 'Backup reminders',
    'settings_reminder_backup_sub':
        'Reminds you if no backup was taken for 7 days or more.',
    'settings_reminder_target': 'Target deadline reminders',
    'settings_reminder_target_sub':
        'Warns when 3 days or fewer are left in the month and target items remain.',
    // Common labels
    'common_save': 'Save',
    'common_cancel': 'Cancel',
    'common_delete': 'Delete',
    'common_search': 'Search',
    'common_back': 'Back',
    'common_add': 'Add',
    'common_share': 'Share',
    'common_restore': 'Restore',
    'common_remove_pin': 'Remove PIN',
    'loading_data': 'Loading data…',
  };

  /// Returns the string for [key] in language [languageCode] ('bn'/'en').
  /// Unknown keys fall back to the Bengali string, then to the key itself.
  static String t(String key, String languageCode) {
    final map = languageCode == 'en' ? en : bn;
    return map[key] ?? bn[key] ?? key;
  }

  /// True when [languageCode] is a supported code ('bn' or 'en').
  static bool isSupported(String languageCode) =>
      languageCode == 'bn' || languageCode == 'en';
}
