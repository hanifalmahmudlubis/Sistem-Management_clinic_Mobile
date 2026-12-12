import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, GotrueAsyncStorage, SupabaseClient;

/// Penyimpanan PKCE di memori (di aplikasi dipakai SharedPreferences).
class MemoryStorage extends GotrueAsyncStorage {
  final _data = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _data[key];
  @override
  Future<void> removeItem({required String key}) async => _data.remove(key);
  @override
  Future<void> setItem({required String key, required String value}) async => _data[key] = value;
}

const _mailApi = 'http://127.0.0.1:54324/api/v1';

({String url, String key}) integrationConfig() {
  var url = const String.fromEnvironment('SUPABASE_URL');
  var key = const String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty || key.isEmpty) {
    final f = File('config/local.json');
    if (f.existsSync()) {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      url = j['SUPABASE_URL'] as String;
      key = j['SUPABASE_ANON_KEY'] as String;
    }
  }
  return (url: url, key: key);
}

Future<Map<String, dynamic>> _getJson(String url) async {
  final client = HttpClient();
  try {
    final req = await client.getUrl(Uri.parse(url));
    final res = await req.close();
    return jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

/// Menunggu email terbaru untuk [email] dan mengambil kode 6 angka darinya.
/// [exclude] berisi kode yang sudah dipakai sebelumnya.
Future<String> readCode(String email, {Set<String> exclude = const {}}) async {
  for (var i = 0; i < 40; i++) {
    final list = await _getJson('$_mailApi/search?query=${Uri.encodeQueryComponent('to:$email')}');
    final messages = (list['messages'] as List).cast<Map<String, dynamic>>();
    for (final m in messages) {
      final body = await _getJson('$_mailApi/message/${m['ID']}');
      final match = RegExp(r'\b(\d{6})\b').firstMatch(body['Text'] as String? ?? '');
      if (match != null && !exclude.contains(match.group(1))) return match.group(1)!;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  fail('Tidak ada email kode untuk $email');
}

/// TOTP RFC 6238 (SHA-1, 30 detik, 6 digit) untuk mensimulasikan aplikasi authenticator.
String totp(String base32Secret) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final clean = base32Secret.replaceAll('=', '').replaceAll(' ', '').toUpperCase();
  final bytes = <int>[];
  var buffer = 0, bits = 0;
  for (final ch in clean.split('')) {
    buffer = (buffer << 5) | alphabet.indexOf(ch);
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes.add((buffer >> bits) & 0xff);
    }
  }
  final counter = DateTime.now().millisecondsSinceEpoch ~/ 1000 ~/ 30;
  final msg = ByteData(8)..setUint64(0, counter);
  final h = Hmac(sha1, bytes).convert(msg.buffer.asUint8List()).bytes;
  final o = h.last & 0x0f;
  final bin = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return (bin % 1000000).toString().padLeft(6, '0');
}

/// Mengubah peran lewat psql di kontainer database lokal (sama seperti pemilik proyek
/// mengubahnya lewat SQL; tidak memakai kunci service_role).
Future<void> setRole(String email, String role) async {
  final r = await Process.run('docker', [
    'exec',
    'supabase_db_klinikku',
    'psql',
    '-U',
    'postgres',
    '-v',
    'ON_ERROR_STOP=1',
    '-c',
    "update public.profiles set role = '$role' where id = (select id from auth.users where email = '$email')",
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
}

SupabaseClient newClient() {
  final cfg = integrationConfig();
  return SupabaseClient(cfg.url, cfg.key, authOptions: AuthClientOptions(pkceAsyncStorage: MemoryStorage()));
}
