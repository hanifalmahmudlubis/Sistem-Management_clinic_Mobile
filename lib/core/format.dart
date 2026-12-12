import 'package:intl/intl.dart';

/// `75000` -> `Rp 75.000`; `0` -> `Gratis`.
String formatRupiah(int amount) {
  if (amount <= 0) return 'Gratis';
  final digits = amount.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return 'Rp $buf';
}

/// `4.5` -> `4,5`.
String formatRating(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// `1250000` -> `Rp 1.250.000`; `0` -> `Rp 0` (untuk pendapatan, bukan harga layanan).
String formatRupiahAmount(int amount) => NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0).format(amount);
