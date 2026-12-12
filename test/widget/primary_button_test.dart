import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/widgets.dart';

void main() {
  testWidgets('PrimaryButton mengunci diri selama proses dan memanggil sekali', (
    tester,
  ) async {
    final done = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PrimaryButton(
            label: 'Simpan',
            onPressed: () {
              calls++;
              return done.future;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);
    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('Simpan'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    expect(calls, 2);
  });

  testWidgets('PrimaryButton tanpa onPressed dinonaktifkan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PrimaryButton(label: 'Simpan', onPressed: null)),
      ),
    );
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
}
