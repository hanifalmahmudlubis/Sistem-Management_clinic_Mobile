import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'core/env.dart';
import 'core/links.dart';
import 'core/csv.dart';
import 'core/prescription_pdf.dart';
import 'core/reminders.dart';
import 'core/theme.dart';
import 'data/admin_repository.dart';
import 'data/auth_repository.dart';
import 'data/catalog_repository.dart';
import 'data/clinic_repository.dart';
import 'data/doctor_repository.dart';
import 'data/patient_repository.dart';
import 'features/clinic/scanner_view.dart';
import 'router.dart';
import 'state/booking_draft.dart';
import 'state/reminder_sync.dart';
import 'state/session.dart';

class KlinikApp extends StatefulWidget {
  const KlinikApp({super.key});

  @override
  State<KlinikApp> createState() => _KlinikAppState();
}

class _KlinikAppState extends State<KlinikApp> {
  GoRouter? _router;
  SupabaseAuthRepository? _repo;
  Session? _session;
  CatalogRepository? _catalog;
  ClinicRepository? _clinic;
  AdminRepository? _admin;
  PatientRepository? _patient;
  DoctorRepository? _doctor;
  ReminderScheduler? _scheduler;
  ReminderSync? _reminders;
  final BookingDraft _draft = BookingDraft();

  @override
  void initState() {
    super.initState();
    if (Env.isConfigured) {
      final repo = SupabaseAuthRepository(Supabase.instance.client);
      final session = Session(repo);
      _repo = repo;
      _session = session;
      _catalog = SupabaseCatalogRepository(Supabase.instance.client);
      _clinic = SupabaseClinicRepository(Supabase.instance.client);
      _admin = SupabaseAdminRepository(Supabase.instance.client);
      _patient = SupabasePatientRepository(Supabase.instance.client);
      _doctor = SupabaseDoctorRepository(Supabase.instance.client);
      _scheduler = createReminderScheduler();
      _reminders = ReminderSync(patient: _patient!, scheduler: _scheduler!)..attach(session);
      _draft.attach(session);
      _draft.restore(); // pilihan janji yang tersimpan (mis. setelah muat ulang OAuth web)
      _router = buildRouter(session);
    }
  }

  @override
  void dispose() {
    _reminders?.dispose();
    _router?.dispose();
    _session?.dispose();
    _draft.dispose();
    _repo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const locale = Locale('id', 'ID');
    const delegates = GlobalMaterialLocalizations.delegates;
    const supported = [Locale('id', 'ID'), Locale('en')];
    final router = _router;
    if (router == null) {
      return const MaterialApp(
        title: 'KlinikKu',
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: supported,
        localizationsDelegates: delegates,
        home: _ConfigMissingScreen(),
      );
    }
    return MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: _repo!),
        Provider<CatalogRepository>.value(value: _catalog!),
        Provider<ClinicRepository>.value(value: _clinic!),
        Provider<AdminRepository>.value(value: _admin!),
        Provider<PatientRepository>.value(value: _patient!),
        Provider<DoctorRepository>.value(value: _doctor!),
        Provider<ReminderScheduler>.value(value: _scheduler!),
        Provider<ReminderSync>.value(value: _reminders!),
        ChangeNotifierProvider<BookingDraft>.value(value: _draft),
        Provider<PdfSharer>.value(value: defaultPdfSharer),
        Provider<CsvSharer>.value(value: defaultCsvSharer),
        Provider<UrlOpener>.value(value: defaultUrlOpener),
        Provider<ScannerBuilder>.value(value: defaultScannerBuilder),
        ChangeNotifierProvider<Session>.value(value: _session!),
      ],
      child: MaterialApp.router(
        title: 'KlinikKu',
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: supported,
        localizationsDelegates: delegates,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        routerConfig: router,
      ),
    );
  }
}

class _ConfigMissingScreen extends StatelessWidget {
  const _ConfigMissingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Konfigurasi belum diisi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              SizedBox(height: 8),
              Text(
                'Jalankan aplikasi dengan --dart-define-from-file=config/local.json.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
