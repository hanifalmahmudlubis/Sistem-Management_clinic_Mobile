import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/safe_next.dart';
import 'core/wib.dart';
import 'features/admin/admin_shell.dart';
import 'features/admin/audit_log_screen.dart';
import 'features/admin/clinic_review_screen.dart';
import 'features/admin/clinics_screen.dart';
import 'features/admin/doctor_review_screen.dart';
import 'features/admin/overview_screen.dart';
import 'features/admin/reports_screen.dart';
import 'features/admin/review_queue_screen.dart';
import 'features/account/account_screen.dart';
import 'features/account/delete_account_screen.dart';
import 'features/account/favorites_screen.dart';
import 'features/account/health_profile_screen.dart';
import 'features/account/notifications_screen.dart';
import 'features/account/patient_code_screen.dart';
import 'features/account/privacy_screen.dart';
import 'features/auth/complete_profile_screen.dart';
import 'features/auth/doctor_invite_screen.dart';
import 'features/auth/email_code_screen.dart';
import 'features/auth/load_failed_screen.dart';
import 'features/auth/mfa_challenge_screen.dart';
import 'features/auth/mfa_enroll_screen.dart';
import 'features/auth/partner_sign_in_screen.dart';
import 'features/auth/partner_sign_up_screen.dart';
import 'features/auth/reset_password_screen.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/booking/booking_done_screen.dart';
import 'features/booking/booking_screen.dart';
import 'features/browse/clinic_screen.dart';
import 'features/browse/directory_clinic_screen.dart';
import 'features/browse/home_screen.dart';
import 'features/browse/search_screen.dart';
import 'features/clinic/calendar_screen.dart';
import 'features/clinic/check_in_screen.dart';
import 'features/clinic/doctor_form_screen.dart';
import 'features/clinic/invoice_form_screen.dart';
import 'features/clinic/invoices_screen.dart';
import 'features/clinic/more_screen.dart';
import 'features/clinic/report_screen.dart';
import 'features/clinic/reviews_screen.dart';
import 'features/clinic/services_screen.dart';
import 'features/clinic/time_off_screen.dart';
import 'features/clinic/today_screen.dart';
import 'features/clinic/walk_in_screen.dart';
import 'features/doctor/account_screen.dart';
import 'features/doctor/archive_screen.dart';
import 'features/doctor/doctor_shell.dart';
import 'features/doctor/patient_screen.dart';
import 'features/doctor/queue_screen.dart';
import 'features/doctor/record_form_screen.dart';
import 'features/doctor/schedule_screen.dart';
import 'features/history/history_screen.dart';
import 'features/history/invoice_screen.dart';
import 'features/history/record_screen.dart';
import 'features/clinic/doctors_screen.dart';
import 'features/clinic/onboarding_screen.dart';
import 'features/clinic/profile_screen.dart';
import 'features/clinic/sessions_editor.dart';
import 'features/clinic/status_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/tab_pages.dart';
import 'features/visits/reschedule_screen.dart';
import 'features/visits/visit_screen.dart';
import 'features/visits/visits_screen.dart';
import 'models/account.dart';
import 'state/session.dart';

/// Halaman terbuka untuk siapa saja, tanpa dialihkan. Tab Janji/Riwayat/Akun menampilkan ajakan masuk untuk tamu.
const _publicPaths = {'/', '/cari', '/janji', '/janji/pilih', '/riwayat', '/akun', '/mitra/atur-ulang'};
const _publicPrefixes = ['/klinik/', '/direktori/'];

/// Halaman masuk/daftar: tidak berguna lagi bila sesi sudah siap.
const _entryPaths = {'/masuk', '/masuk/kode', '/mitra/masuk', '/mitra/daftar'};

/// Halaman langkah wajib sesudah masuk (hanya valid pada tahap tertentu).
const _gatePaths = {'/masuk/lengkapi', '/mitra/mfa/daftar', '/mitra/mfa'};

/// Halaman mitra (klinik/dokter): tamu diarahkan ke login mitra, bukan login pasien.
bool _isPartnerPage(String path) => path.startsWith('/mitra/') || path == '/undangan-dokter';

/// Panel admin: hanya sesi kuat (password + authenticator) dengan peran admin. Ini hanya lapisan UI;
/// hak sebenarnya dijaga RLS dan fungsi database.
bool _isAdminPage(String path) {
  final p = path.toLowerCase();
  return p == '/admin' || p.startsWith('/admin/');
}

/// Ruang kerja dokter: hanya sesi kuat dengan peran dokter. Sama seperti admin, ini lapisan UI; RLS yang menjaga data.
bool _isDoctorPage(String path) {
  final p = path.toLowerCase();
  return p == '/dokter' || p.startsWith('/dokter/');
}

const _loadingPath = '/memuat';
const _loadFailedPath = '/gagal-muat';

String? _gateFor(SessionStage stage) => switch (stage) {
  SessionStage.needsProfile => '/masuk/lengkapi',
  SessionStage.needsMfaEnroll => '/mitra/mfa/daftar',
  SessionStage.needsMfaCode => '/mitra/mfa',
  SessionStage.needsPasswordSignIn => '/mitra/masuk',
  _ => null,
};

String _withNext(String path, String next) => Uri(path: path, queryParameters: {'next': next}).toString();

/// Aturan pengalihan. Mengembalikan lokasi tujuan, atau null bila tetap di tempat.
///
/// [role] dibutuhkan untuk halaman `/admin` dan `/dokter`: selain admin (atau dokter) pada sesi kuat
/// ([SessionStage.ready]) dialihkan ke `/` (ke `/mitra/masuk` bila perlu masuk ulang dengan password).
String? resolveRedirect(SessionStage stage, Uri uri, {Role? role}) {
  final path = uri.path;
  final gatedRole = _isAdminPage(path) ? Role.admin : (_isDoctorPage(path) ? Role.doctor : null);
  if (gatedRole != null && stage != SessionStage.loading && stage != SessionStage.loadFailed) {
    if (stage == SessionStage.ready && role == gatedRole) return null;
    return stage == SessionStage.needsPasswordSignIn ? '/mitra/masuk' : '/';
  }
  final isPublic = _publicPaths.contains(path) || _publicPrefixes.any(path.startsWith);
  final isEntry = _entryPaths.contains(path);
  final isGate = _gatePaths.contains(path);
  final isLoadingPage = path == _loadingPath || path == _loadFailedPath;
  final isProtected = !isPublic && !isEntry && !isGate && !isLoadingPage;
  // Tujuan akhir sesudah langkah wajib selesai: `next` bila ada, jika tidak halaman yang diminta.
  final String carry = (isEntry || isGate || isLoadingPage) ? safeNext(uri.queryParameters['next']) : uri.toString();

  switch (stage) {
    case SessionStage.loading:
      return isProtected ? _withNext(_loadingPath, carry) : null;
    case SessionStage.loadFailed:
      // Pengguna punya sesi tersimpan: jangan tampilkan UI tamu, hanya layar coba lagi.
      return path == _loadFailedPath ? null : _withNext(_loadFailedPath, carry);
    case SessionStage.guest:
      if (isLoadingPage) return carry;
      if (path == '/masuk/lengkapi') return '/masuk';
      if (path == '/mitra/mfa' || path == '/mitra/mfa/daftar') return '/mitra/masuk';
      if (isProtected) return _withNext(_isPartnerPage(path) ? '/mitra/masuk' : '/masuk', carry);
      return null;
    case SessionStage.ready:
      return (isEntry || isGate || isLoadingPage) ? carry : null;
    default:
      final gate = _gateFor(stage)!;
      if (path == gate) return null;
      if (isProtected || isEntry || isGate || isLoadingPage) return _withNext(gate, carry);
      return null;
  }
}

/// [clock] hanya untuk tes (mis. peringatan masa izin); bawaannya waktu perangkat.
GoRouter buildRouter(Session session, {String initialLocation = '/', DateTime Function()? clock}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: session,
  redirect: (context, state) => resolveRedirect(session.stage, state.uri, role: session.role),
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
        GoRoute(
          path: '/janji',
          builder: (context, state) => AccountGatedTab(
            title: 'Janji',
            guestTitle: 'Masuk untuk membuat janji',
            guestMessage: 'Janji temu Anda akan tampil di sini setelah Anda masuk.',
            signedInMessage: 'Belum ada janji. Cari klinik di Beranda untuk memulai.',
            signedInBuilder: (_) => const VisitsBody(),
            location: '/janji',
            icon: Icons.event_outlined,
          ),
        ),
        GoRoute(
          path: '/riwayat',
          builder: (context, state) => AccountGatedTab(
            title: 'Riwayat',
            guestTitle: 'Masuk untuk melihat riwayat',
            guestMessage: 'Riwayat kunjungan Anda akan tampil di sini setelah Anda masuk.',
            signedInMessage: 'Belum ada riwayat kunjungan.',
            signedInBuilder: (_) => const HistoryBody(),
            location: '/riwayat',
            icon: Icons.history,
          ),
        ),
        GoRoute(path: '/akun', builder: (context, state) => const AccountTab()),
      ],
    ),
    ShellRoute(
      builder: (context, state, child) => ClinicShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/mitra/hari-ini', builder: (context, state) => TodayScreen(clock: clock)),
        GoRoute(path: '/mitra/kalender', builder: (context, state) => CalendarScreen(clock: clock)),
        GoRoute(path: '/mitra/dokter', builder: (context, state) => const DoctorsScreen()),
        GoRoute(path: '/mitra/tagihan', builder: (context, state) => const InvoicesScreen()),
        GoRoute(
          path: '/mitra/tagihan/baru',
          builder: (context, state) => InvoiceFormScreen(appointmentId: state.uri.queryParameters['janji'], clock: clock),
        ),
        GoRoute(path: '/mitra/tagihan/:id', builder: (context, state) => InvoiceDetailScreen(id: state.pathParameters['id']!)),
        GoRoute(path: '/mitra/lainnya', builder: (context, state) => const MoreScreen()),
        GoRoute(path: '/mitra/check-in', builder: (context, state) => const CheckInScreen()),
        GoRoute(path: '/mitra/pasien-langsung', builder: (context, state) => const WalkInScreen()),
        GoRoute(path: '/mitra/cuti', builder: (context, state) => TimeOffScreen(clock: clock)),
        GoRoute(path: '/mitra/cuti/baru', builder: (context, state) => TimeOffFormScreen(clock: clock)),
        GoRoute(path: '/mitra/layanan', builder: (context, state) => const ServicesScreen()),
        GoRoute(path: '/mitra/ulasan', builder: (context, state) => const ClinicReviewsScreen()),
        GoRoute(path: '/mitra/laporan', builder: (context, state) => ReportScreen(clock: clock)),
      ],
    ),
    ShellRoute(
      builder: (context, state, child) => AdminShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/admin', builder: (context, state) => const OverviewScreen()),
        GoRoute(path: '/admin/antrean', builder: (context, state) => const ReviewQueueScreen()),
        GoRoute(path: '/admin/klinik', builder: (context, state) => const AdminClinicsScreen()),
        GoRoute(path: '/admin/laporan', builder: (context, state) => const ReportsScreen()),
        GoRoute(path: '/admin/log', builder: (context, state) => const AuditLogScreen()),
      ],
    ),
    ShellRoute(
      builder: (context, state, child) => DoctorShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/dokter', builder: (context, state) => DoctorQueueScreen(clock: clock)),
        GoRoute(path: '/dokter/arsip', builder: (context, state) => DoctorArchiveScreen(clock: clock)),
        GoRoute(path: '/dokter/jadwal', builder: (context, state) => DoctorScheduleScreen(clock: clock)),
        GoRoute(path: '/dokter/akun', builder: (context, state) => const DoctorAccountScreen()),
      ],
    ),
    GoRoute(
      path: '/dokter/arsip/:id',
      builder: (context, state) => DoctorRecordScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/dokter/pasien/:id',
      builder: (context, state) => DoctorPatientScreen(id: state.pathParameters['id']!, clock: clock),
    ),
    GoRoute(
      path: '/dokter/rekam/:id',
      builder: (context, state) => RecordFormScreen(appointmentId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/admin/klinik/:id',
      builder: (context, state) => ClinicReviewScreen(id: state.pathParameters['id']!, clock: clock),
    ),
    GoRoute(
      path: '/admin/dokter/:id',
      builder: (context, state) => DoctorReviewScreen(id: state.pathParameters['id']!, clock: clock),
    ),
    GoRoute(
      path: '/cari',
      builder: (context, state) => SearchScreen(initialSpecialty: int.tryParse(state.uri.queryParameters['spesialis'] ?? '')),
    ),
    GoRoute(path: '/klinik/:id', builder: (context, state) => ClinicScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/direktori/:id', builder: (context, state) => DirectoryClinicScreen(id: state.pathParameters['id']!)),
    // Memilih jam terbuka untuk tamu; `/janji/baru` (konfirmasi) butuh login dan dipakai sebagai `next`.
    GoRoute(path: '/janji/pilih', builder: (context, state) => _booking(state, clock)),
    GoRoute(path: '/janji/baru', builder: (context, state) => _booking(state, clock)),
    GoRoute(path: '/janji/selesai/:id', builder: (context, state) => BookingDoneScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/janji/:id', builder: (context, state) => VisitScreen(id: state.pathParameters['id']!, clock: clock)),
    GoRoute(path: '/janji/:id/ubah', builder: (context, state) => RescheduleScreen(id: state.pathParameters['id']!, clock: clock)),
    GoRoute(path: '/riwayat/:id', builder: (context, state) => RecordScreen(id: state.pathParameters['id']!)),
    GoRoute(path: '/tagihan/:appointmentId', builder: (context, state) => InvoiceScreen(appointmentId: state.pathParameters['appointmentId']!)),
    GoRoute(path: '/akun/kesehatan', builder: (context, state) => HealthProfileScreen(clock: clock)),
    GoRoute(path: '/akun/favorit', builder: (context, state) => const FavoritesScreen()),
    GoRoute(path: '/akun/pemberitahuan', builder: (context, state) => const NotificationsScreen()),
    GoRoute(path: '/akun/kode-pasien', builder: (context, state) => PatientCodeScreen(clock: clock)),
    GoRoute(path: '/akun/privasi', builder: (context, state) => const PrivacyScreen()),
    GoRoute(path: '/akun/hapus', builder: (context, state) => const DeleteAccountScreen()),
    GoRoute(path: _loadingPath, builder: (context, state) => const Scaffold(body: Center(child: CircularProgressIndicator()))),
    GoRoute(path: _loadFailedPath, builder: (context, state) => const LoadFailedScreen()),
    GoRoute(path: '/masuk', builder: (context, state) => SignInScreen(next: state.uri.queryParameters['next'])),
    GoRoute(
      path: '/masuk/kode',
      builder: (context, state) =>
          EmailCodeScreen(email: state.uri.queryParameters['email'] ?? '', next: state.uri.queryParameters['next']),
    ),
    GoRoute(path: '/masuk/lengkapi', builder: (context, state) => const CompleteProfileScreen()),
    GoRoute(path: '/mitra/masuk', builder: (context, state) => PartnerSignInScreen(
        verified: state.uri.queryParameters['verified'] == '1',
        passwordReset: state.uri.queryParameters['reset'] == '1',
      )),
    GoRoute(path: '/mitra/daftar', builder: (context, state) => const PartnerSignUpScreen()),
    GoRoute(path: '/mitra/atur-ulang', builder: (context, state) => const ResetPasswordScreen()),
    GoRoute(path: '/mitra/mfa/daftar', builder: (context, state) => const MfaEnrollScreen()),
    GoRoute(path: '/mitra/mfa', builder: (context, state) => const MfaChallengeScreen()),
    GoRoute(
      path: '/mitra/mulai',
      builder: (context, state) => OnboardingScreen(directoryId: state.uri.queryParameters['direktori']),
    ),
    GoRoute(path: '/mitra/status', builder: (context, state) => ClinicStatusScreen(clock: clock)),
    GoRoute(path: '/mitra/profil', builder: (context, state) => const ClinicProfileScreen()),
    GoRoute(path: '/mitra/dokter/baru', builder: (context, state) => const DoctorFormScreen()),
    GoRoute(
      path: '/mitra/dokter/:id',
      builder: (context, state) => DoctorFormScreen(doctorId: state.pathParameters['id']),
    ),
    GoRoute(
      path: '/mitra/dokter/:id/jadwal',
      builder: (context, state) => DoctorSessionsScreen(doctorId: state.pathParameters['id']!),
    ),
    GoRoute(path: '/undangan-dokter', builder: (context, state) => const DoctorInviteScreen()),
  ],
);

BookingScreen _booking(GoRouterState state, DateTime Function()? clock) {
  final q = state.uri.queryParameters;
  return BookingScreen(
    // Kunci memaksa layar dibuat ulang bila pilihan di alamat berubah.
    key: ValueKey(state.uri.toString()),
    doctorId: (q['dokter'] ?? '').isEmpty ? null : q['dokter'],
    date: parseIsoDate(q['tanggal']),
    startsAt: DateTime.tryParse(q['jam'] ?? '')?.toUtc(),
    clock: clock,
  );
}
