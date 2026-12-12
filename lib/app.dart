import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'features/auth/login_screen.dart';
import 'features/auth/no_clinic_screen.dart';
import 'features/shell/home_shell.dart';
import 'models/models.dart';
import 'state/session.dart';

/// Pilihan warna tema klinik (white-label). Semua lolos kontras 4.5:1 untuk teks putih.
const clinicColors = <int, String>{
  0xFF0E7490: 'Teal Medis',
  0xFF1D4ED8: 'Biru',
  0xFF047857: 'Hijau',
  0xFF4338CA: 'Indigo',
  0xFF7E22CE: 'Ungu',
  0xFFBE185D: 'Merah Muda',
  0xFFC2410C: 'Oranye',
  0xFF334155: 'Abu Gelap',
};

/// Tema minimalis: latar polos, permukaan abu sangat muda tanpa border,
/// warna klinik hanya untuk aksi utama & elemen terpilih.
ThemeData buildTheme(Color seed, Brightness brightness) {
  final light = brightness == Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness, primary: light ? seed : null);
  final bg = light ? Colors.white : scheme.surface;
  final soft = light ? const Color(0xFFF3F5F7) : scheme.surfaceContainer;
  final radius = BorderRadius.circular(12);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(centerTitle: false, backgroundColor: bg, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: soft,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    // Field ber-outline tipis: label mengambang tetap terbaca di dalam notch.
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      side: BorderSide.none,
      backgroundColor: soft,
      selectedColor: scheme.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.5), space: 1, thickness: 1),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: scheme.primary.withValues(alpha: 0.12),
    ),
  );
  // Judul AppBar & label chip mewarisi font tema (bukan TextStyle baru) agar konsisten di semua platform.
  return base.copyWith(
    chipTheme: base.chipTheme.copyWith(
      labelStyle: base.textTheme.labelLarge?.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: base.textTheme.labelLarge?.copyWith(color: scheme.onPrimary),
    ),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
  );
}

class KlinikApp extends StatelessWidget {
  const KlinikApp({super.key});

  @override
  Widget build(BuildContext context) {
    final seed = Color(context.select<Session, int>((s) => s.clinic?.colorValue ?? Clinic.defaultColor));
    final title = context.select<Session, String>((s) => s.clinic?.name ?? 'KlinikKu');
    return MaterialApp(
      title: title,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(seed, Brightness.light),
      darkTheme: buildTheme(seed, Brightness.dark),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const AuthGate(),
    );
  }
}

/// Menentukan layar awal dari status sesi.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<Session, SessionStatus>((s) => s.status);
    return switch (status) {
      SessionStatus.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
      SessionStatus.signedOut => const LoginScreen(),
      SessionStatus.noProfile || SessionStatus.noClinic => const NoClinicScreen(),
      SessionStatus.ready => const HomeShell(),
    };
  }
}
