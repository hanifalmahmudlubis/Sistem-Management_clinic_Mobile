import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/session.dart';

void main() {
  final paths = ['/admin', '/admin/antrean', '/admin/klinik', '/admin/klinik/c1', '/admin/dokter/d1', '/admin/log'];

  group('gerbang /admin: tahap sesi x peran', () {
    test('hanya admin pada sesi kuat (ready) yang lolos', () {
      for (final p in paths) {
        expect(resolveRedirect(SessionStage.ready, Uri.parse(p), role: Role.admin), isNull, reason: p);
      }
    });

    test('peran selain admin pada sesi ready diarahkan ke /', () {
      for (final role in [Role.user, Role.clinic, Role.doctor, null]) {
        for (final p in paths) {
          expect(resolveRedirect(SessionStage.ready, Uri.parse(p), role: role), '/', reason: '$role $p');
        }
      }
    });

    test('tamu diarahkan ke /', () {
      for (final p in paths) {
        expect(resolveRedirect(SessionStage.guest, Uri.parse(p)), '/', reason: p);
      }
    });

    test('mitra yang belum sepenuhnya masuk tidak lolos, apa pun perannya', () {
      for (final role in [Role.user, Role.clinic, Role.doctor, Role.admin]) {
        for (final stage in [SessionStage.needsProfile, SessionStage.needsMfaEnroll, SessionStage.needsMfaCode]) {
          expect(resolveRedirect(stage, Uri.parse('/admin'), role: role), '/', reason: '$stage $role');
        }
        // Perlu memasukkan password lagi: ke halaman masuk mitra.
        expect(resolveRedirect(SessionStage.needsPasswordSignIn, Uri.parse('/admin'), role: role), '/mitra/masuk');
      }
    });

    test('saat memuat tidak ada keputusan; setelah siap, admin kembali ke tujuannya', () {
      expect(resolveRedirect(SessionStage.loading, Uri.parse('/admin/log'), role: null), '/memuat?next=%2Fadmin%2Flog');
      expect(resolveRedirect(SessionStage.loadFailed, Uri.parse('/admin'), role: null), startsWith('/gagal-muat'));
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/memuat?next=%2Fadmin%2Flog'), role: Role.admin), '/admin/log');
    });

    test('jalur yang hanya mirip /admin tidak ikut digerbang', () {
      expect(resolveRedirect(SessionStage.guest, Uri.parse('/administrasi')), isNot('/'));
    });

    test('variasi penulisan jalur', () {
      // Jalur dengan garis miring akhir dan query tetap digerbang.
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/admin/'), role: Role.user), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/admin?x=1'), role: Role.user), '/');
      expect(resolveRedirect(SessionStage.guest, Uri.parse('/admin/'), role: null), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/admin/'), role: Role.admin), isNull);
      // GoRouter sebenarnya case-sensitive; perbandingan huruf kecil di gerbang hanyalah pengaman tambahan.
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/Admin'), role: Role.user), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/ADMIN/log'), role: Role.clinic), '/');
    });

    test('next=/admin pada halaman masuk tidak membawa pengguna biasa ke panel', () {
      // Dari halaman masuk pengguna biasa dibawa ke tujuan `next`; di sana gerbang admin mengalihkannya ke /.
      final first = resolveRedirect(SessionStage.ready, Uri.parse('/masuk?next=/admin'), role: Role.user);
      expect(first, '/admin');
      expect(resolveRedirect(SessionStage.ready, Uri.parse(first!), role: Role.user), '/');
    });
  });
}
