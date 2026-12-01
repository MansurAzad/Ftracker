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
    final textTheme = GoogleFonts.hindSiliguriTextTheme(
      const TextTheme(
        headlineSmall: TextStyle(
            fontSize: 22, fontWeight: FontWeight.w700, height: 1.25,
            color: AppColors.textPrimary),
        titleLarge: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w700, height: 1.3,
            color: AppColors.textPrimary),
        titleMedium: TextStyle(
            fontSize: 16, fontWeight: FontWeight.w600, height: 1.3,
            color: AppColors.textPrimary),
        bodyLarge: TextStyle(
            fontSize: 15, height: 1.45, color: AppColors.textPrimary),
        bodyMedium: TextStyle(
            fontSize: 14, height: 1.45, color: AppColors.textPrimary),
        bodySmall: TextStyle(
            fontSize: 12.5, height: 1.4, color: AppColors.textSecondary),
        labelLarge: TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600,
            color: AppColors.textPrimary),
      ),
    );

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
}
