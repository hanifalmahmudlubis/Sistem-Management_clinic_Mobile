import 'package:flutter/material.dart';

/// Token desain KlinikKu v3 (lihat docs/DESIGN_SYSTEM.md): hijau tentara + putih + biru muda.
/// Font Plus Jakarta Sans dibundel sebagai aset (lisensi OFL), tanpa unduhan saat berjalan.
abstract final class AppColors {
  // Terang
  static const onBrand = Colors.white; // teks/ikon di atas forest dan deep
  static const onPrimaryDark = Color(0xFF0B2415);
  static const forest = Color(0xFF1F5C3A); // primary
  static const deep = Color(0xFF163F29); // navigasi bawah, banner, bayangan
  static const mint = Color(0xFFE3EFE6); // primaryContainer
  static const onMint = Color(0xFF163F29);
  static const orange = Color(0xFFE36A1B); // aksen non-teks (ikon, tombol panah)
  static const orangeText = Color(0xFFB4500C); // oranye sebagai teks di atas putih
  static const peach = Color(0xFFFDEBDD); // secondaryContainer
  static const surface = Color(0xFFFFFFFF); // kartu
  static const background = Color(0xFFF1F3F1);
  static const ink = Color(0xFF18221B);
  static const muted = Color(0xFF556157);
  static const field = Color(0xFF6E7B71); // garis kolom isian (>= 3:1)
  static const warn = Color(0xFFA84A0A); // teks peringatan (4,96:1 di atas peach)
  static const warnSoft = Color(0xFFFDEBDD);
  static const danger = Color(0xFFA3261C);
  static const dangerSoft = Color(0xFFFBE3E0);
  // Gelap
  static const backgroundDark = Color(0xFF0E1712);
  static const surfaceDark = Color(0xFF16231B);
  static const primaryDark = Color(0xFF8FD3A8);
  static const mintDark = Color(0xFF25452F);
  static const orangeDark = Color(0xFFF4A36A);
  static const peachDark = Color(0xFF3E2A1A);
  static const inkDark = Color(0xFFE6EFE8);
  static const mutedDark = Color(0xFFAEBBB1);
  static const lineDark = Color(0xFF2A3A30);
  static const fieldDark = Color(0xFF7E9086);
  static const warnDark = Color(0xFFF4A36A);
  static const warnSoftDark = Color(0xFF3E2A1A);
  static const dangerDark = Color(0xFFFFB4AB);
  static const dangerSoftDark = Color(0xFF4A1E1A);

  /// Bayangan lembut berlapis (hijau tipis) untuk kartu terang; mode gelap memakai garis, bukan bayangan.
  static const cardShadow = [
    BoxShadow(color: Color(0x0D163F29), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x12163F29), blurRadius: 24, offset: Offset(0, 8)),
  ];

  /// Bayangan saat kartu ditekan (mengecil).
  static const cardShadowPressed = [
    BoxShadow(color: Color(0x0D163F29), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x12163F29), blurRadius: 8, offset: Offset(0, 2)),
  ];
}

/// Token teks di luar skala tema (angka hero tiket).
abstract final class AppText {
  static const ticketHero = TextStyle(fontSize: 56, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -1.5);
}

/// Jarak (kelipatan 4).
abstract final class Gap {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, edge = 20.0, xl = 24.0, xxl = 32.0;
}

/// Sudut: sengaja bertingkat, bukan satu radius untuk semua.
abstract final class Radii {
  static const button = 14.0, field = 14.0, card = 20.0, tile = 20.0, banner = 24.0, header = 28.0, ticket = 24.0;
}

const fontFamily = 'PlusJakartaSans';

/// Lebar isi maksimum agar baris tetap terbaca di layar lebar.
const double contentMaxWidth = 720;

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = dark
      ? const ColorScheme.dark(
          primary: AppColors.primaryDark,
          onPrimary: AppColors.onPrimaryDark,
          primaryContainer: AppColors.mintDark,
          onPrimaryContainer: Color(0xFFD5EBDC),
          secondary: AppColors.orangeDark,
          onSecondary: Color(0xFF3A1A05),
          secondaryContainer: AppColors.peachDark,
          onSecondaryContainer: Color(0xFFFFE0CC),
          tertiary: AppColors.orangeDark,
          error: AppColors.dangerDark,
          onError: Color(0xFF410002),
          errorContainer: AppColors.dangerSoftDark,
          onErrorContainer: AppColors.dangerDark,
          surface: AppColors.backgroundDark,
          onSurface: AppColors.inkDark,
          onSurfaceVariant: AppColors.mutedDark,
          surfaceContainerLowest: AppColors.backgroundDark,
          surfaceContainerLow: AppColors.surfaceDark,
          surfaceContainer: AppColors.surfaceDark,
          surfaceContainerHigh: AppColors.surfaceDark,
          surfaceContainerHighest: AppColors.surfaceDark,
          outline: AppColors.fieldDark,
          outlineVariant: AppColors.lineDark,
        )
      : const ColorScheme.light(
          primary: AppColors.forest,
          onPrimary: Colors.white,
          primaryContainer: AppColors.mint,
          onPrimaryContainer: AppColors.onMint,
          secondary: AppColors.orangeText,
          onSecondary: Colors.white,
          secondaryContainer: AppColors.peach,
          onSecondaryContainer: Color(0xFF6B2E05),
          tertiary: AppColors.orange,
          error: AppColors.danger,
          onError: Colors.white,
          errorContainer: AppColors.dangerSoft,
          onErrorContainer: AppColors.danger,
          surface: AppColors.background,
          onSurface: AppColors.ink,
          onSurfaceVariant: AppColors.muted,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainerHighest: Colors.white,
          outline: AppColors.field,
          outlineVariant: Color(0xFFE2E7E2),
        );

  final base = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: fontFamily,
  );
  final text = base.textTheme
      .apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
        fontFamily: fontFamily,
      )
      .copyWith(
        headlineMedium: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.15),
        headlineSmall: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.3, height: 1.2),
        titleLarge: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.2, height: 1.3),
        titleMedium: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0, height: 1.3),
        titleSmall: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0, height: 1.3),
        bodyLarge: const TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.55),
        bodyMedium: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400, height: 1.5),
        bodySmall: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, height: 1.45),
        labelLarge: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.1),
        labelMedium: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.1),
        labelSmall: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.1),
      )
      .apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
        fontFamily: fontFamily,
      );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Radii.button),
  );
  const minSize = Size(48, 48);
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.field),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text,
    primaryTextTheme: text,
    visualDensity: VisualDensity.standard,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerHighest,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: dark ? AppColors.orangeDark : AppColors.orange,
      minVerticalPadding: Gap.sm,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: minSize,
        shape: buttonShape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minSize,
        shape: buttonShape,
        side: BorderSide(color: scheme.primary),
        foregroundColor: scheme.primary,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: minSize,
        shape: buttonShape,
        foregroundColor: scheme.primary,
        textStyle: text.labelLarge,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: field(scheme.outline),
      enabledBorder: field(scheme.outline),
      focusedBorder: field(scheme.primary, 2),
      errorBorder: field(scheme.error),
      focusedErrorBorder: field(scheme.error, 2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
      backgroundColor: scheme.surfaceContainerHighest,
      selectedColor: scheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: Gap.sm),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: const StadiumBorder(),
      height: 72,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: minSize,
        backgroundColor: scheme.surfaceContainerHighest,
        selectedBackgroundColor: scheme.primaryContainer,
        selectedForegroundColor: scheme.primary,
        foregroundColor: scheme.onSurfaceVariant,
        side: BorderSide(color: scheme.outline),
        textStyle: text.labelLarge,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      indicatorColor: scheme.primaryContainer,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.ticket),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.ticket)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: buttonShape,
    ),
  );
}
