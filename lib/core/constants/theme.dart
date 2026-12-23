import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'colors.dart';

ThemeData getAppTheme() {
  return ThemeData(
    scaffoldBackgroundColor: Colors.transparent,
    primaryColor: AppColors.primary,
    dividerColor: AppColors.divider,
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      surface: AppColors.glassCard,
      background: AppColors.background,
    ),
    cardTheme: CardThemeData(
      color: AppColors.glassCard,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: AppColors.glassBorder, width: 1),
        borderRadius: BorderRadius.circular(24),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.textMain,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: GoogleFonts.nunito(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: AppColors.textMain,
      ),
    ),
    buttonTheme: const ButtonThemeData(
      buttonColor: AppColors.primary,
      textTheme: ButtonTextTheme.primary,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const StadiumBorder(),
        minimumSize: const Size(48, 48), // easy to tap
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: GoogleFonts.nunito(
          fontSize: 17,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        textStyle: GoogleFonts.nunito(
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.inputBorder, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.inputBorder, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
      labelStyle: GoogleFonts.nunito(fontSize: 17, color: AppColors.textSecondary),
      hintStyle: GoogleFonts.nunito(fontSize: 17, color: AppColors.textMuted),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.primary,
      selectionColor: AppColors.primary.withValues(alpha: 0.25),
      selectionHandleColor: AppColors.primary,
    ),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.textSecondary),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      constraints: BoxConstraints(minWidth: 480, maxWidth: 480), // full width on phones
    ),
    dividerTheme: const DividerThemeData(color: AppColors.divider),
    textTheme: TextTheme(
      // Friendly, modern rounded sans (Nunito)
      displayLarge: GoogleFonts.nunito(fontSize: 34, letterSpacing: 0, fontWeight: FontWeight.w800, color: AppColors.textMain),
      displayMedium: GoogleFonts.nunito(fontSize: 30, letterSpacing: 0, fontWeight: FontWeight.w800, color: AppColors.textMain),
      displaySmall: GoogleFonts.nunito(fontSize: 26, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      headlineLarge: GoogleFonts.nunito(fontSize: 24, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      headlineMedium: GoogleFonts.nunito(fontSize: 22, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      headlineSmall: GoogleFonts.nunito(fontSize: 20, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      titleLarge: GoogleFonts.nunito(fontSize: 20, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      titleMedium: GoogleFonts.nunito(fontSize: 18, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      titleSmall: GoogleFonts.nunito(fontSize: 16, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),

      bodyLarge: GoogleFonts.nunito(fontSize: 18, color: AppColors.textMain, letterSpacing: 0, fontWeight: FontWeight.w500),
      bodyMedium: GoogleFonts.nunito(fontSize: 16, color: AppColors.textMain, letterSpacing: 0, fontWeight: FontWeight.w500),
      bodySmall: GoogleFonts.nunito(fontSize: 14.5, color: AppColors.textSecondary, letterSpacing: 0, fontWeight: FontWeight.w500),
      labelLarge: GoogleFonts.nunito(fontSize: 16, letterSpacing: 0, fontWeight: FontWeight.w700, color: AppColors.textMain),
      labelSmall: GoogleFonts.nunito(fontSize: 14, letterSpacing: 0, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
      labelMedium: GoogleFonts.nunito(fontSize: 14.5, letterSpacing: 0, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
    ),
  );
}
