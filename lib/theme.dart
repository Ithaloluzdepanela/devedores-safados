import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens — brutalist black + hazard yellow.
class AppColors {
  static const bg = Color(0xFF000000);
  static const surface = Color(0xFF0A0A0A);
  static const surfaceAlt = Color(0xFF141414);
  static const border = Color(0xFF1F1F1F);
  static const borderStrong = Color(0xFF2E2E2E);
  static const accent = Color(0xFFFFDD00);
  static const accentInk = Color(0xFF000000);
  static const ink = Color(0xFFF5F5F0);
  static const inkDim = Color(0xFF7A7A7A);
  static const inkFaint = Color(0xFF4A4A4A);
  static const danger = Color(0xFFFF2D2D);
}

/// Diagonal hazard stripes — used on debt headers.
class HazardStripes extends StatelessWidget {
  final double height;
  const HazardStripes({super.key, this.height = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          tileMode: TileMode.repeated,
          colors: [
            AppColors.accent,
            AppColors.accent,
            AppColors.bg,
            AppColors.bg,
          ],
          stops: [0.0, 0.5, 0.5, 1.0],
        ),
      ),
    );
  }
}

ThemeData buildTheme() {
  final display = GoogleFonts.antonTextTheme();
  final mono = GoogleFonts.jetBrainsMonoTextTheme();

  final textTheme = TextTheme(
    displayLarge: display.displayLarge?.copyWith(
        color: AppColors.ink, letterSpacing: -0.5, fontWeight: FontWeight.w400),
    displayMedium: display.displayMedium?.copyWith(color: AppColors.ink),
    headlineLarge: display.headlineLarge?.copyWith(
        color: AppColors.ink, letterSpacing: 0.5),
    headlineMedium: display.headlineMedium?.copyWith(
        color: AppColors.ink, letterSpacing: 0.5),
    headlineSmall: display.headlineSmall
        ?.copyWith(color: AppColors.ink, letterSpacing: 1.0),
    titleLarge: display.titleLarge?.copyWith(
        color: AppColors.ink, letterSpacing: 1.2, fontWeight: FontWeight.w400),
    titleMedium: display.titleMedium
        ?.copyWith(color: AppColors.ink, letterSpacing: 1.5),
    titleSmall: mono.titleSmall
        ?.copyWith(color: AppColors.inkDim, letterSpacing: 1.5),
    bodyLarge: mono.bodyLarge?.copyWith(color: AppColors.ink),
    bodyMedium: mono.bodyMedium?.copyWith(color: AppColors.ink),
    bodySmall: mono.bodySmall?.copyWith(color: AppColors.inkDim),
    labelLarge: mono.labelLarge?.copyWith(
        color: AppColors.ink, fontWeight: FontWeight.w600, letterSpacing: 1.2),
    labelMedium: mono.labelMedium?.copyWith(
        color: AppColors.inkDim, letterSpacing: 1.5),
    labelSmall: mono.labelSmall?.copyWith(
        color: AppColors.inkDim, letterSpacing: 1.5),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.bg,
    dividerColor: AppColors.border,
    splashFactory: NoSplash.splashFactory,
    textTheme: textTheme,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.accentInk,
      secondary: AppColors.accent,
      onSecondary: AppColors.accentInk,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      error: AppColors.danger,
      onError: AppColors.ink,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.anton(
        color: AppColors.ink,
        fontSize: 22,
        letterSpacing: 2.0,
      ),
      iconTheme: const IconThemeData(color: AppColors.accent),
      actionsIconTheme: const IconThemeData(color: AppColors.accent),
      shape: const Border(
        bottom: BorderSide(color: AppColors.accent, width: 2),
      ),
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(color: AppColors.border, width: 1.5),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      labelStyle: GoogleFonts.jetBrainsMono(
        color: AppColors.inkDim,
        letterSpacing: 1.5,
        fontSize: 11,
      ),
      floatingLabelStyle: GoogleFonts.jetBrainsMono(
        color: AppColors.accent,
        letterSpacing: 1.5,
        fontSize: 11,
      ),
      hintStyle: GoogleFonts.jetBrainsMono(color: AppColors.inkFaint),
      prefixStyle: GoogleFonts.jetBrainsMono(color: AppColors.accent),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: AppColors.border, width: 1.5),
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: AppColors.border, width: 1.5),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: AppColors.accent, width: 2),
      ),
      disabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: AppColors.inkFaint, width: 1),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: AppColors.accentInk,
      elevation: 0,
      hoverElevation: 0,
      focusElevation: 0,
      highlightElevation: 0,
      extendedTextStyle: GoogleFonts.anton(
        color: AppColors.accentInk,
        letterSpacing: 2.5,
        fontSize: 16,
      ),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.accent),
        foregroundColor: const WidgetStatePropertyAll(AppColors.accentInk),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
        textStyle: WidgetStatePropertyAll(
          GoogleFonts.anton(letterSpacing: 2.0, fontSize: 14),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: const WidgetStatePropertyAll(AppColors.accent),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
        textStyle: WidgetStatePropertyAll(
          GoogleFonts.jetBrainsMono(
              letterSpacing: 1.5, fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: const WidgetStatePropertyAll(AppColors.accent),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      side: const BorderSide(color: AppColors.inkDim, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? AppColors.accent : AppColors.surface),
      checkColor: const WidgetStatePropertyAll(AppColors.accentInk),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(color: AppColors.accent, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.accent,
      contentTextStyle: GoogleFonts.jetBrainsMono(
          color: AppColors.accentInk, fontWeight: FontWeight.w600),
      actionTextColor: AppColors.accentInk,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.accent,
      textColor: AppColors.ink,
      tileColor: AppColors.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.accent,
      linearTrackColor: AppColors.border,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      side: const BorderSide(color: AppColors.border, width: 1.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      labelStyle: GoogleFonts.jetBrainsMono(
          color: AppColors.ink, fontWeight: FontWeight.w600, letterSpacing: 1.0),
    ),
  );
}
