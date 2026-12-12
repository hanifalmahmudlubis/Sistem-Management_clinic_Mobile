import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/data/admin_repository.dart';
import 'package:klinikku/features/admin/audit_log_screen.dart';
import 'package:klinikku/models/admin.dart';
import 'package:provider/provider.dart';

import '../fakes/fake_admin_repository.dart';

/// Argumen pertama (action) dari setiap panggilan `private.log(...)` di migrasi dan skrip.
List<String> logActionArguments() {
  final files = [
    for (final f in Directory(
      'supabase/migrations',
    ).listSync().whereType<File>())
      f,
    for (final f in Directory('supabase/snippets').listSync().whereType<File>())
      f,
  ].where((f) => f.path.endsWith('.sql'));
  final out = <String>[];
  for (final f in files) {
    final sql = f.readAsStringSync();
    var from = 0;
    while (true) {
      final i = sql.indexOf('private.log(', from);
      if (i < 0) break;
      var j = i + 'private.log('.length, depth = 1, inQuote = false;
      final start = j;
      int? firstComma;
      while (j < sql.length && depth > 0) {
        final c = sql[j];
        if (c == "'") inQuote = !inQuote;
        if (!inQuote) {
          if (c == '(') depth++;
          if (c == ')') depth--;
          if (c == ',' && depth == 1) firstComma ??= j;
        }
        j++;
      }
      // Definisi fungsi (`private.log(action text, ...`) tidak punya literal; dilewati di bawah.
      out.add(sql.substring(start, firstComma ?? j - 1));
      from = j;
    }
  }
  return out;
}

final _insertRe = RegExp(
  r'insert\s+into\s+public\.audit_logs',
  caseSensitive: false,
);
final _insertValuesRe = RegExp(
  r'insert\s+into\s+public\.audit_logs[^;]*?values\s*\(([^;]*?)\)\s*;',
  caseSensitive: false,
  dotAll: true,
);

/// Jumlah `insert into public.audit_logs` pada [sql], apa pun bentuknya (huruf besar, insert..select, banyak baris).
int auditInsertCount(String sql) => _insertRe.allMatches(sql).length;

/// Aksi literal pada `insert into public.audit_logs (...) values (actor, 'aksi', ...)` yang ditulis langsung
/// (tanpa private.log), mis. account_deleted yang sengaja tanpa pelaku. Bentuk lain tidak terbaca (lihat tes di bawah).
List<String> directActionsIn(String sql) {
  final out = <String>[];
  for (final m in _insertValuesRe.allMatches(sql)) {
    final args = m.group(1)!.split(',');
    if (args.length < 2) continue;
    final lit = RegExp(r"^\s*'([a-z_]+)'\s*$").firstMatch(args[1]);
    if (lit != null) out.add(lit.group(1)!);
  }
  return out;
}

List<File> _migrations() => Directory(
  'supabase/migrations',
).listSync().whereType<File>().where((f) => f.path.endsWith('.sql')).toList();

List<String> directAuditInsertActions() => [
  for (final f in _migrations()) ...directActionsIn(f.readAsStringSync()),
];

Set<String> actionsWrittenByDatabase() {
  final out = <String>{...directAuditInsertActions()};
  for (final arg in logActionArguments()) {
    for (final m in RegExp(r"'([a-z_]+)'").allMatches(arg)) {
      final a = m.group(1)!;
      // 'clinic_' || p_decision: tiga keputusan yang mungkin (decide_clinic).
      if (a == 'clinic_') {
        out.addAll([
          'clinic_approved',
          'clinic_needs_revision',
          'clinic_rejected',
        ]);
      } else {
        out.add(a);
      }
    }
  }
  return out;
}

void main() {
  test(
    'pemindai: insert langsung ke audit_logs yang aksinya tak terbaca membuat tes gagal',
    () {
      // Bentuk yang dibaca: satu baris values dengan literal.
      const ok =
          "insert into public.audit_logs (actor_id, action) values (null, 'account_deleted');";
      expect(auditInsertCount(ok), 1);
      expect(directActionsIn(ok), ['account_deleted']);
      // Bentuk yang TIDAK terbaca harus tetap terhitung sebagai insert, sehingga selisihnya terdeteksi.
      for (final sql in [
        "INSERT INTO public.audit_logs (action) VALUES ('X_Y'), ('z');",
        "insert into public.audit_logs (actor_id, action) select id, 'a_b' from public.profiles;",
        "insert  into\npublic.audit_logs (actor_id, action) values (null, v_action);",
      ]) {
        expect(auditInsertCount(sql), 1, reason: sql);
        expect(directActionsIn(sql).length, lessThan(1), reason: sql);
      }
    },
  );

  test(
    'setiap insert langsung ke audit_logs punya aksi literal yang terbaca (kecuali private.log)',
    () {
      var inserts = 0, readable = 0;
      for (final f in _migrations()) {
        final sql = f.readAsStringSync();
        inserts += auditInsertCount(sql);
        readable += directActionsIn(sql).length;
      }
      // Satu insert yang sah tanpa literal: isi fungsi private.log (aksi berupa parameter). Lainnya wajib terbaca
      // agar labelnya bisa diperiksa; bila gagal, ubah penulisannya atau perluas pemindai.
      expect(
        inserts - 1,
        readable,
        reason: 'ada insert ke audit_logs yang aksinya tak terbaca pemindai',
      );
    },
  );

  test('setiap aksi log di database punya label Indonesia', () {
    final written = actionsWrittenByDatabase();
    expect(
      written,
      containsAll([
        'invoice_voided',
        'clinic_submitted',
        'doctor_linked',
        'admin_note',
        'admin_promoted',
        'account_deleted',
        'directory_hidden',
      ]),
    );
    final missing = written
        .where((a) => !auditActionLabels.containsKey(a))
        .toList();
    expect(missing, isEmpty, reason: 'belum ada label untuk: $missing');
    for (final label in auditActionLabels.values) {
      expect(label, isNotEmpty);
    }
  });

  testWidgets('Log menampilkan Tagihan dibatalkan, bukan teks mentah', (
    tester,
  ) async {
    final admin = FakeAdminRepository()
      ..log = [
        AuditEntry(
          id: 2,
          action: 'invoice_voided',
          target: 'invoice',
          createdAt: DateTime.utc(2026, 12, 11, 3),
        ),
        AuditEntry(
          id: 1,
          action: 'aksi_baru_yang_belum_dikenal',
          target: 'clinic',
          createdAt: DateTime.utc(2026, 12, 11, 2),
        ),
      ];
    await tester.pumpWidget(
      Provider<AdminRepository>.value(
        value: admin,
        child: const MaterialApp(home: AuditLogScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tagihan dibatalkan'), findsOneWidget);
    expect(find.text('invoice_voided'), findsNothing);
    expect(
      find.textContaining('tagihan'),
      findsOneWidget,
    ); // "Oleh sistem · tagihan"
    // Aksi yang belum dikenal tetap tampil apa adanya (jangan hilang dari log).
    expect(find.text('aksi_baru_yang_belum_dikenal'), findsOneWidget);
  });
}
