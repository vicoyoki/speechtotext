
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue.shade600, brightness: Brightness.light),
    fontFamily: GoogleFonts.inter().fontFamily,
  );

  static final ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue.shade400, brightness: Brightness.dark),
    fontFamily: GoogleFonts.inter().fontFamily,
  );
}
