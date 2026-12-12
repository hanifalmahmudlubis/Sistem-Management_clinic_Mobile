// Logika bisnis murni (tanpa Flutter/Supabase) agar bisa di-unit-test. Lihat test/unit/logic_test.dart.

/// Jadwal praktik satu hari, jam dalam format "HH:mm".
class DaySchedule {
  final String start;
  final String end;
  const DaySchedule(this.start, this.end);
}

const weekdayNames = {'1': 'Senin', '2': 'Selasa', '3': 'Rabu', '4': 'Kamis', '5': 'Jumat', '6': 'Sabtu', '7': 'Minggu'};

/// Ringkas jadwal mingguan: hari berurutan dengan jam sama digabung.
/// {1..7: 08-20} → "Sen–Min 08:00–20:00"; {1,3: 13-17} → "Sen, Rab 13:00–17:00".
String summarizeSchedule(Map<String, DaySchedule> schedule) {
  if (schedule.isEmpty) return 'Belum ada jadwal';
  String short(int d) => weekdayNames['$d']!.substring(0, 3);
  final byHours = <String, List<int>>{};
  for (var d = 1; d <= 7; d++) {
    final s = schedule['$d'];
    if (s != null) byHours.putIfAbsent('${s.start}–${s.end}', () => []).add(d);
  }
  return byHours.entries
      .map((e) {
        final runs = <String>[];
        var i = 0;
        final days = e.value;
        while (i < days.length) {
          var j = i;
          while (j + 1 < days.length && days[j + 1] == days[j] + 1) {
            j++;
          }
          runs.add(j - i >= 2 ? '${short(days[i])}–${short(days[j])}' : [for (var k = i; k <= j; k++) short(days[k])].join(', '));
          i = j + 1;
        }
        return '${runs.join(', ')} ${e.key}';
      })
      .join(' · ');
}

/// Item tagihan.
class InvoiceItem {
  final String name;
  final int price; // rupiah, integer agar tidak ada error pembulatan
  final int qty;
  const InvoiceItem({required this.name, required this.price, this.qty = 1});

  int get subtotal => price * qty;
}

int invoiceTotal(List<InvoiceItem> items) => items.fold(0, (sum, i) => sum + i.subtotal);

/// Validasi item tagihan; mengembalikan pesan error atau null jika valid.
String? validateInvoiceItems(List<InvoiceItem> items) {
  if (items.isEmpty) return 'Tambahkan minimal satu item';
  for (final i in items) {
    if (i.name.trim().isEmpty) return 'Nama item tidak boleh kosong';
    if (i.price < 0) return 'Harga tidak boleh negatif';
    if (i.qty < 1) return 'Jumlah minimal 1';
  }
  return null;
}

/// Umur dalam tahun penuh.
int? ageOn(DateTime? birth, DateTime now) {
  if (birth == null) return null;
  var age = now.year - birth.year;
  if (now.month < birth.month || (now.month == birth.month && now.day < birth.day)) age--;
  return age;
}
