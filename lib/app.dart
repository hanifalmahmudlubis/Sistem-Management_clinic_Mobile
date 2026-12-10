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

ThemeData buildTheme(Color seed, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness, primary: brightness == Brightness.light ? seed : null);
  final radius = BorderRadius.circular(14);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: brightness == Brightness.light ? const Color(0xFFF5F8FA) : scheme.surface,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: brightness == Brightness.light ? const Color(0xFFF5F8FA) : scheme.surface,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2)),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: scheme.surfaceContainerLowest, indicatorColor: scheme.primaryContainer),
  );
  // Judul AppBar mewarisi font tema (bukan TextStyle baru) agar konsisten di semua platform.
  return base.copyWith(
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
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
