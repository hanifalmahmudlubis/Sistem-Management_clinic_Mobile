import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/safe_next.dart';
import 'package:klinikku/core/validators.dart';

void main() {
  group('safeNext', () {
    test('menerima path internal', () {
      expect(safeNext('/janji/buat?dokter=3'), '/janji/buat?dokter=3');
      expect(safeNext('/'), '/');
    });

    test('menolak URL luar dan bentuk yang menyerupainya', () {
      for (final bad in [
        'https://jahat.id',
        'http://jahat.id/x',
        '//jahat.id',
        '///jahat.id',
        r'/\jahat.id',
        r'\\jahat.id',
        'jahat.id',
        'javascript:alert(1)',
        '/ok\nhttps://jahat.id',
        '',
        null,
      ]) {
        expect(safeNext(bad), '/', reason: '$bad');
      }
    });
  });

  group('validator', () {
    test('password minimal 12 karakter', () {
      expect(V.password('a' * 11), isNotNull);
      expect(V.password('a' * 12), isNull);
      expect(V.password(null), isNotNull);
    });
    test('kode 6 angka', () {
      expect(V.code('123456'), isNull);
      expect(V.code('12345'), isNotNull);
      expect(V.code('12345a'), isNotNull);
    });
    test('nama', () {
      expect(V.name('A'), isNotNull);
      expect(V.name('Budi'), isNull);
    });
  });
}
