import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/app.dart';

void main() {
  testWidgets('tanpa konfigurasi aplikasi menampilkan pesan, bukan crash', (tester) async {
    await tester.pumpWidget(const KlinikApp());
    await tester.pumpAndSettle();
    expect(find.text('Konfigurasi belum diisi'), findsOneWidget);
  });
}
