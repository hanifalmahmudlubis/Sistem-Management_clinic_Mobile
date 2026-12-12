import 'package:flutter/material.dart';

/// Token desain KlinikKu v3 (lihat docs/DESIGN_SYSTEM.md). Hanya font sistem.
abstract final class AppColors {
  // Terang
  static const ink = Color(0xFF1B2559); // primary: biru tinta
  static const inkSoft = Color(0xFFE6E9F7); // primaryContainer
  static const saffron = Color(
    0xFF8A5200,
  ); // secondary: kunyit tua (teks 6.0:1 di atas putih)
  static const saffronSoft = Color(0xFFFBEBD0);
  static const paper = Color(0xFFF7F8FB);
  static const line = Color(0xFFC9CEDD);
  static const text = Color(0xFF151A30);
  static const textMuted = Color(0xFF4A5170);
  static const ok = Color(0xFF14663A);
  static const okSoft = Color(0xFFDDF3E5);
  static const danger = Color(0xFFA8231B);
  // Gelap
  static const inkDark = Color(0xFFB5BEFF);
  static const paperDark = Color(0xFF11142A);
  static const surfaceDark = Color(0xFF1A1E38);
  static const lineDark = Color(0xFF3A4066);
  static const textDark = Color(0xFFEEF0FA);
  static const textMutedDark = Color(0xFFB4BAD6);
  static const okDark = Color(0xFF7BD79D);
  static const saffronDark = Color(0xFFF2B866);
}

/// Jarak (kelipatan 4).
abstract final class Gap {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
}

/// Lebar isi maksimum agar baris tetap terbaca di layar lebar.
const double contentMaxWidth = 720;

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = dark
      ? const ColorScheme.dark(
          primary: AppColors.inkDark,
          onPrimary: Color(0xFF0E1230),
          primaryContainer: Color(0xFF2A3166),
          onPrimaryContainer: AppColors.textDark,
          secondary: AppColors.saffronDark,
          onSecondary: Color(0xFF2B1A00),
          secondaryContainer: Color(0xFF4A3410),
          onSecondaryContainer: Color(0xFFFFE2B3),
          tertiary: AppColors.okDark,
          error: Color(0xFFFFB4AB),
          onError: Color(0xFF410002),
          surface: AppColors.paperDark,
          onSurface: AppColors.textDark,
          onSurfaceVariant: AppColors.textMutedDark,
          surfaceContainerHighest: AppColors.surfaceDark,
          outline: Color(0xFF7C84AD),
          outlineVariant: AppColors.lineDark,
        )
      : const ColorScheme.light(
          primary: AppColors.ink,
          onPrimary: Colors.white,
          primaryContainer: AppColors.inkSoft,
          onPrimaryContainer: AppColors.ink,
          secondary: AppColors.saffron,
          onSecondary: Colors.white,
          secondaryContainer: AppColors.saffronSoft,
          onSecondaryContainer: Color(0xFF4A2B00),
          tertiary: AppColors.ok,
          error: AppColors.danger,
          onError: Colors.white,
          surface: AppColors.paper,
          onSurface: AppColors.text,
          onSurfaceVariant: AppColors.textMuted,
          surfaceContainerHighest: Colors.white,
          outline: Color(0xFF6B7396),
          outlineVariant: AppColors.line,
        );

  final base = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    useMaterial3: true,
  );
  final text = base.textTheme
      .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
      .copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1.15,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          height: 1.2,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      );

  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(10)),
  );
  const minSize = Size(48, 48);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerHighest,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minSize, shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        side: BorderSide(color: scheme.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minSize, shape: shape),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      indicatorColor: scheme.primaryContainer,
      height: 68,
      labelTextStyle: WidgetStatePropertyAll(
        text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
