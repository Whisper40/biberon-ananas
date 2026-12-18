import 'package:flutter/material.dart';

/// Palette « Ananas doux » : crème, jaune ananas et vert feuille.
abstract final class AnanasColors {
  static const cream = Color(0xFFFFF8EC);
  static const pineapple = Color(0xFFF6C343);
  static const pineappleSoft = Color(0xFFF3E6CC);
  static const leaf = Color(0xFF3E7D4F);
  static const leafDark = Color(0xFF2C5C39);
  static const leafSoft = Color(0xFFE7F1E6);
  static const leafTrack = Color(0xFFC9DEC8);
  static const ink = Color(0xFF2B2620);
  static const inkMuted = Color(0xFF6B5F52);
  static const danger = Color(0xFFA33A2A);
}

/// Police des titres et des chiffres.
const displayFont = 'Fredoka';

/// Police du texte courant.
const bodyFont = 'Nunito';

ThemeData buildAnanasTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AnanasColors.leaf,
        surface: AnanasColors.cream,
      ).copyWith(
        primary: AnanasColors.leaf,
        onPrimary: Colors.white,
        primaryContainer: AnanasColors.leafSoft,
        onPrimaryContainer: AnanasColors.leafDark,
        secondary: AnanasColors.pineapple,
        onSecondary: AnanasColors.ink,
        secondaryContainer: AnanasColors.pineapple,
        onSecondaryContainer: AnanasColors.ink,
        surface: AnanasColors.cream,
        onSurface: AnanasColors.ink,
        onSurfaceVariant: AnanasColors.inkMuted,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        error: AnanasColors.danger,
      );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: bodyFont,
  );
  TextStyle? display(TextStyle? style, [FontWeight weight = FontWeight.w600]) =>
      style?.copyWith(fontFamily: displayFont, fontWeight: weight);
  final text = base.textTheme;
  final textTheme = text.copyWith(
    displayLarge: display(text.displayLarge),
    displayMedium: display(text.displayMedium),
    displaySmall: display(text.displaySmall),
    headlineLarge: display(text.headlineLarge),
    headlineMedium: display(text.headlineMedium),
    headlineSmall: display(text.headlineSmall),
    titleLarge: display(text.titleLarge),
    titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w800),
  );

  const fieldRadius = BorderRadius.all(Radius.circular(18));
  final roundedButton = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
  );

  return base.copyWith(
    textTheme: textTheme,
    scaffoldBackgroundColor: AnanasColors.cream,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: AnanasColors.cream,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: AnanasColors.ink,
      titleTextStyle: textTheme.headlineSmall?.copyWith(
        color: AnanasColors.ink,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: AnanasColors.leaf, width: 1.5),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: roundedButton,
        textStyle: const TextStyle(
          fontFamily: bodyFont,
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: roundedButton,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(roundedButton),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontFamily: bodyFont, fontWeight: FontWeight.w700),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AnanasColors.ink
              : Colors.white,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AnanasColors.cream
              : AnanasColors.ink,
        ),
        iconColor: const WidgetStatePropertyAll(AnanasColors.cream),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: AnanasColors.pineapple,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: bodyFont,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w700,
          color: states.contains(WidgetState.selected)
              ? AnanasColors.ink
              : AnanasColors.inkMuted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? AnanasColors.ink
              : AnanasColors.inkMuted,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AnanasColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AnanasColors.cream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
  );
}
