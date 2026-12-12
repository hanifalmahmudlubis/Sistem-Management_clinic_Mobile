import 'package:intl/intl.dart';

final _rupiah = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

String rupiah(num value) => _rupiah.format(value);

/// "Kamis, 10 Des 2026"
String longDate(DateTime d) => DateFormat('EEEE, d MMM yyyy', 'id_ID').format(d);

/// "10 Des 2026"
String shortDate(DateTime d) => DateFormat('d MMM yyyy', 'id_ID').format(d);

/// "10 Des 2026 14:05"
String dateTime(DateTime d) => DateFormat('d MMM yyyy HH:mm', 'id_ID').format(d);

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
}
