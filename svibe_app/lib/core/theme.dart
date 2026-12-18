import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SvibeColors {
  // Brand
  static const ink = Color(0xFF0A0909);
  static const pink = Color(0xFFFF63D0);
  static const pinkDark = Color(0xFFC2128C);
  static const pinkLight = Color(0xFFFFEAF8);
  static const white = Color(0xFFFFFFFF);

  // Base / Status (mobile)
  static const textSecondary = Color(0xFF808080);
  static const border = Color(0xFFE6E6E6);
  static const productBg = Color(0xFFF4F2EF);
  static const chipGrey = Color(0xFFF2F2F2);
  static const dashed = Color(0xFFB5B5B5);

  // Personal color (True Autumn)
  static const olive = Color(0xFF6B7A3B);
  static const camel = Color(0xFFC2996B);
  static const rust = Color(0xFFB5472E);
  static const mustard = Color(0xFFD4A117);
  static const terracotta = Color(0xFFC7633D);
  static const deepTeal = Color(0xFF1F706B);
  static const chocolate = Color(0xFF4A2B1A);
  static const cream = Color(0xFFF2E3C7);

  // Partner dashboard (web)
  static const webBg = Color(0xFFF7F7F9);
  static const webTextGrey = Color(0xFF737380);
  static const webTextGreyLight = Color(0xFF9999A6);
  static const webBorder = Color(0xFFE6E6EB);
  static const webTrack = Color(0xFFF0F0F2);
  static const webGreen = Color(0xFF1A8C52);
  static const webGreenLight = Color(0xFFE0F7EB);
  static const webOrange = Color(0xFFB87305);
  static const webOrangeLight = Color(0xFFFFF2D1);
}

class SvibeRadius {
  static const card = 20.0;
  static const dashboard = 16.0;
  static const button = 10.0;
  static const input = 12.0;
  static const image = 14.0;
  static const sheet = 40.0;
}

class AppTheme {
  static ThemeData get darkTheme {
    final poppins = GoogleFonts.poppinsTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: SvibeColors.pink,
        secondary: SvibeColors.pinkDark,
        surface: SvibeColors.ink,
        onPrimary: SvibeColors.white,
        onSecondary: SvibeColors.white,
        onSurface: SvibeColors.white,
      ),
      scaffoldBackgroundColor: SvibeColors.ink,
      textTheme: poppins,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: SvibeColors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SvibeRadius.card),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: SvibeColors.ink,
          foregroundColor: SvibeColors.white,
          elevation: 0,
          minimumSize: const Size(double.infinity, 59),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SvibeRadius.button),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SvibeColors.ink,
          side: const BorderSide(color: SvibeColors.border),
          minimumSize: const Size(double.infinity, 59),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SvibeRadius.button),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SvibeColors.white,
        hintStyle: const TextStyle(color: SvibeColors.textSecondary, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SvibeRadius.input),
          borderSide: const BorderSide(color: SvibeColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SvibeRadius.input),
          borderSide: const BorderSide(color: SvibeColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SvibeRadius.input),
          borderSide: const BorderSide(color: SvibeColors.pink),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: SvibeColors.white,
        selectedItemColor: SvibeColors.ink,
        unselectedItemColor: SvibeColors.textSecondary,
      ),
    );
  }
}
