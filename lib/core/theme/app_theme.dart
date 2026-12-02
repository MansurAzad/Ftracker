import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// রঙের থিওরি:
/// - মূল রঙ: গভীর টিল (teal) — বিশ্বাস ও পেশাদারিত্ব; পুরো অ্যাপে একই
///   রঙের পরিবার (teal → emerald) ব্যবহার করা হয়েছে।
/// - পটভূমি: হালকা নিরপেক্ষ ধূসর-সাদা, কার্ড খাঁটি সাদা — কনটেন্ট
///   পরিষ্কার (crystal clear) দেখায়, ছায়ার বদলে পাতলা বর্ডার।
/// - অর্থবহ রঙ: সবুজ = পাওয়া/সফল, কমলা = অপেক্ষমাণ, লাল = বকেয়া/
///   মেয়াদোত্তীর্ণ, নীল = ব্যাংক/তথ্য। এই অর্থ সব স্ক্রিনে একই।
class AppColors {
  static const primary = Color(0xFF0F766E); // teal 700
  static const primaryDark = Color(0xFF115E59); // teal 800
  static const primarySoft = Color(0xFFE6F4F1); // teal-এর হালকা ছায়া
  static const accent = Color(0xFF10B981); // emerald 500
  static const background = Color(0xFFF7F8FA);
  static const surface = Colors.white;
  static const border = Color(0xFFE5E8EC);
  static const textPrimary = Color(0xFF14202B);
  static const textSecondary = Color(0xFF66727E);
  static const success = Color(0xFF15803D);
  static const successSoft = Color(0xFFE7F6EC);
  static const warning = Color(0xFFB45309);
  static const warningSoft = Color(0xFFFDF1E0);
  static const danger = Color(0xFFB91C1C);
  static const dangerSoft = Color(0xFFFBEAEA);
  static const info = Color(0xFF1D4ED8);
  static const infoSoft = Color(0xFFE8EEFD);

  // ---- ডার্ক থিমের রঙ (AppTheme.dark) ----
  // গভীর টিল/স্লেট পৃষ্ঠতল, হালকা লেখা; অ্যাকসেন্ট টিল একই
  // পরিবারের — শুধু অন্ধকারে পড়া যায় এমন হালকা ছায়া।
  // কনট্রাস্ট: হালকা লেখা (#EDF4F2) গাঢ় পৃষ্ঠে (#0F1F1D) প্রায়
  // 15:1; দ্বিতীয় লেখা (#A7B8B4) প্রায় 7:1 — দুটোই পড়া যায়।
  static const darkPrimary = Color(0xFF2DD4BF); // teal 400 — অন্ধকারে উজ্জ্বল
  static const darkPrimaryDark = Color(0xFF5EEAD4); // teal 300
  static const darkPrimarySoft = Color(0xFF1E3D38);
  static const darkBackground = Color(0xFF0F1F1D);
  static const darkSurface = Color(0xFF1A2E2B);
  static const darkBorder = Color(0xFF2C4541);
  static const darkTextPrimary = Color(0xFFEDF4F2);
  static const darkTextSecondary = Color(0xFFA7B8B4);
  static const darkSuccess = Color(0xFF4ADE80);
  static const darkSuccessSoft = Color(0xFF173B28);
  static const darkWarning = Color(0xFFFBBF24);
  static const darkWarningSoft = Color(0xFF3D2C12);
  static const darkDanger = Color(0xFFF87171);
  static const darkDangerSoft = Color(0xFF3D1D1D);
  static const darkInfo = Color(0xFF93C5FD);
  static const darkInfoSoft = Color(0xFF1B2E4A);
}

/// স্পেসিং ধারাবাহিকতা: সব জায়গায় 4-এর গুণিতক (4/8/12/16/20/24)।
class AppSpacing {
  static const page = EdgeInsets.all(16);
  static const card = EdgeInsets.all(16);
  static const radius = 16.0;
  static const radiusLarge = 20.0;
}

class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      primary: AppColors.primary,
      surface: AppColors.surface,
      error: AppColors.danger,
    );

    // ফন্ট: Hind Siliguri — বাংলার জন্য পরিষ্কার ও মার্জিত,
    // সংখ্যা ও ইংরেজিতেও ভালো দেখায়।
    final textTheme =
        _textTheme(AppColors.textPrimary, AppColors.textSecondary);

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.border),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        iconTheme: IconThemeData(color: AppColors.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: border,
        enabledBorder: border,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        labelStyle: const TextStyle(color: AppColors.textSecondary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(0, 50),
          side: const BorderSide(color: AppColors.primary),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.primarySoft,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99)),
        labelStyle: const TextStyle(
            fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primarySoft,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? AppColors.primaryDark
                  : AppColors.textSecondary,
            )),
        iconTheme: WidgetStateProperty.resolveWith((states) =>
            IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? AppColors.primaryDark
                  : AppColors.textSecondary,
            )),
      ),
      dividerTheme: const DividerThemeData(
          color: AppColors.border, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLarge)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.primary),
    );
  }

  /// হালকা থিমের মতোই কাঠামো, শুধু রঙ গাঢ় — গভীর টিল/স্লেট
  /// পৃষ্ঠতল (#0F1F1D / #1A2E2B), হালকা লেখা, একই টিল পরিবারের
  /// অ্যাকসেন্ট (অন্ধকারে পড়ার জন্য teal 400)। কার্ড, টেক্সট
  /// ফিল্ড, বটম নেভিগেশন বার, অ্যাপ বার, ডায়ালগ ও বটম শিট —
  /// সবই ডার্ক সারফেস/বর্ডার ব্যবহার করে, যাতে হালকা থিমের
  /// মতোই পরিষ্কার দেখায়।
  ///
  /// সীমা: যেসব উইজেট/স্ক্রিন AppColors-এর হালকা রঙ সরাসরি
  /// (যেমন AppColors.textSecondary, AppColors.primarySoft)
  /// হার্ডকোড করে ব্যবহার করে, সেগুলো ডার্ক মোডে থিমের রঙ
  /// পায় না — ThemeData শুধু থিম-চালিত উইজেট বদলায়। Settings
  /// স্ক্রিনে এই সমস্যা ঠিক করা হয়েছে; বাকি স্ক্রিনগুলো
  /// ভবিষ্যতে Theme.of(context) ব্যবহার করলে পুরোপুরি ঠিক হবে।
  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.dark,
      primary: AppColors.darkPrimary,
      onPrimary: AppColors.darkBackground,
      surface: AppColors.darkSurface,
      error: AppColors.darkDanger,
    );

    final textTheme = _textTheme(
        AppColors.darkTextPrimary, AppColors.darkTextSecondary);

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.darkBorder),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: AppColors.darkTextPrimary,
        ),
        iconTheme: IconThemeData(color: AppColors.darkTextPrimary),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
          side: const BorderSide(color: AppColors.darkBorder),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: border,
        enabledBorder: border,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              const BorderSide(color: AppColors.darkPrimary, width: 1.6),
        ),
        labelStyle:
            const TextStyle(color: AppColors.darkTextSecondary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.darkPrimary,
          foregroundColor: AppColors.darkBackground,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkPrimary,
          minimumSize: const Size(0, 50),
          side: const BorderSide(color: AppColors.darkPrimary),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.darkPrimary,
        foregroundColor: AppColors.darkBackground,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkPrimarySoft,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99)),
        labelStyle: const TextStyle(
            fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.darkSurface,
        indicatorColor: AppColors.darkPrimarySoft,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? AppColors.darkPrimaryDark
                  : AppColors.darkTextSecondary,
            )),
        iconTheme: WidgetStateProperty.resolveWith((states) =>
            IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? AppColors.darkPrimaryDark
                  : AppColors.darkTextSecondary,
            )),
      ),
      dividerTheme: const DividerThemeData(
          color: AppColors.darkBorder, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLarge)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkTextPrimary,
        contentTextStyle:
            const TextStyle(color: AppColors.darkBackground),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.darkPrimary),
    );
  }

  /// হালকা/গাঢ় — দুই থিমেরই একই Hind Siliguri টেক্সট থিম,
  /// শুধু মূল ও দ্বিতীয় লেখার রঙ আলাদা।
  static TextTheme _textTheme(Color textPrimary, Color textSecondary) {
    return GoogleFonts.hindSiliguriTextTheme(
      TextTheme(
        headlineSmall: TextStyle(
            fontSize: 22, fontWeight: FontWeight.w700, height: 1.25,
            color: textPrimary),
        titleLarge: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w700, height: 1.3,
            color: textPrimary),
        titleMedium: TextStyle(
            fontSize: 16, fontWeight: FontWeight.w600, height: 1.3,
            color: textPrimary),
        bodyLarge: TextStyle(
            fontSize: 15, height: 1.45, color: textPrimary),
        bodyMedium: TextStyle(
            fontSize: 14, height: 1.45, color: textPrimary),
        bodySmall: TextStyle(
            fontSize: 12.5, height: 1.4, color: textSecondary),
        labelLarge: TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600,
            color: textPrimary),
      ),
    );
  }
}
