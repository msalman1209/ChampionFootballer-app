import 'package:flutter/material.dart';

/// Design tokens copied from the Champion Footballer website
/// (Next.js frontend: src/app/globals.css, src/app/rewards/page.tsx,
///  src/app/player/[id]/career/page.tsx, src/Components/viewteam/viewteam.tsx).
class AppColors {
  AppColors._();

  static const Color background = Color(0xFF0E0E0E); // page background
  static const Color surface = Color(0xFF121316); // card background
  static const Color surface2 = Color(0xFF18191E); // raised card
  static const Color surface3 = Color(0xFF16181D); // header / modal
  static const Color border = Color(0xFF22242A);
  static const Color borderLight = Color(0xFF2C2F38);

  static const Color primary = Color(0xFF00A77F); // CF green (home team)
  static const Color primaryDark = Color(0xFF007C4E);
  static const Color away = Color(0xFFE56A16); // away team orange
  static const Color awayDark = Color(0xFF884A20);
  static const Color red = Color(0xFFA7281D); // XP circle / champion red
  static const Color redBright = Color(0xFFE74C3C);
  static const Color gold = Color(0xFFFFC000); // XP text
  static const Color goldBorder = Color(0xFFD4AF37); // medal border
  static const Color blue = Color(0xFF4AA3FF);
  static const Color purple = Color(0xFF9B59B6);

  static const Color text = Color(0xFFFFFFFF);
  static const Color textDim = Color(0xFF8A94A6);
  static const Color textMuted = Color(0xFF717D8F);
  static const Color textFaint = Color(0xFF656F7D);
  static const Color success = Color(0xFF22C55E);
  static const Color error = Color(0xFFEF4444);
}

class AppTheme {
  AppTheme._();

  static const String fontFamily = 'WoodfordBournePro';

  static ThemeData get dark {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.primary,
      secondary: AppColors.away,
      surface: AppColors.surface,
      error: AppColors.error,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: fontFamily,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface3,
        foregroundColor: AppColors.text,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          fontSize: 18,
          letterSpacing: 0.5,
          color: AppColors.text,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface2,
        hintStyle: const TextStyle(color: AppColors.textMuted),
        labelStyle: const TextStyle(color: AppColors.textDim),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface3,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
        selectedLabelStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
      dividerColor: AppColors.border,
      textTheme: const TextTheme(
        displayLarge: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w900,
            color: AppColors.text),
        displayMedium: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w800,
            color: AppColors.text),
        titleLarge: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w800,
            color: AppColors.text),
        titleMedium: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            color: AppColors.text),
        bodyLarge: TextStyle(fontFamily: fontFamily, color: AppColors.text),
        bodyMedium: TextStyle(fontFamily: fontFamily, color: AppColors.text),
        bodySmall:
            TextStyle(fontFamily: fontFamily, color: AppColors.textDim),
        labelLarge: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            color: AppColors.text),
      ),
    );
  }
}

/// Small text-style helpers matching the website's headings.
class AppText {
  AppText._();

  static const TextStyle pageTitle = TextStyle(
    fontFamily: AppTheme.fontFamily,
    fontWeight: FontWeight.w800,
    fontSize: 22,
    color: AppColors.text,
    letterSpacing: 0.4,
  );
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: AppTheme.fontFamily,
    fontWeight: FontWeight.w800,
    fontSize: 17,
    color: AppColors.text,
  );
  static const TextStyle cardTitle = TextStyle(
    fontFamily: AppTheme.fontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 15,
    color: AppColors.text,
  );
  static const TextStyle dim = TextStyle(
    fontFamily: AppTheme.fontFamily,
    fontSize: 13,
    color: AppColors.textDim,
  );
  static const TextStyle smallDim = TextStyle(
    fontFamily: AppTheme.fontFamily,
    fontSize: 11.5,
    color: AppColors.textMuted,
  );
}
