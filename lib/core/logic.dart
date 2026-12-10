// Logika bisnis murni (tanpa Flutter/Firebase) agar bisa di-unit-test. Lihat test/logic_test.dart.
import 'dart:math';

/// Role pengguna. Urutan tidak penting; gunakan helper di bawah untuk cek hak.
class Roles {
  static const owner = 'owner';
  static const admin = 'admin';
  static const receptionist = 'receptionist';
  static const doctor = 'doctor';
  static const patient = 'patient';

  static const staff = {owner, admin, receptionist, doctor};
  static const managers = {owner, admin};

  /// Role yang boleh di-assign manajer ke anggota (owner tidak bisa di-assign).
  static const assignable = [patient, receptionist, doctor, admin];

  static const labels = {owner: 'Pemilik', admin: 'Admin', receptionist: 'Resepsionis', doctor: 'Dokter', patient: 'Pasien'};

  static bool isStaff(String role) => staff.contains(role);
  static bool isManager(String role) => managers.contains(role);
  static bool canWriteRecords(String role) => const {owner, admin, doctor}.contains(role);
  static bool canBill(String role) => const {owner, admin, receptionist}.contains(role);
}

/// Status janji temu dan transisi yang sah (ARCHITECTURE §5).
class ApptStatus {
  static const pending = 'pending';
  static const confirmed = 'confirmed';
  static const checkedIn = 'checked_in';
  static const inProgress = 'in_progress';
  static const completed = 'completed';
  static const cancelled = 'cancelled';
  static const noShow = 'no_show';

  static const all = [pending, confirmed, checkedIn, inProgress, completed, cancelled, noShow];

  static const labels = {
    pending: 'Menunggu',
    confirmed: 'Terkonfirmasi',
    checkedIn: 'Antre',
    inProgress: 'Diperiksa',
    completed: 'Selesai',
    cancelled: 'Dibatalkan',
    noShow: 'Tidak hadir',
  };

  static const _next = {
    pending: [confirmed, cancelled],
    confirmed: [checkedIn, cancelled, noShow],
    checkedIn: [inProgress, cancelled],
    inProgress: [completed],
  };

  static List<String> nextOf(String from) => _next[from] ?? const [];

  static bool canTransition(String from, String to) => nextOf(from).contains(to);

  /// Status yang masih "memegang" slot jadwal dokter.
  static bool holdsSlot(String status) => status != cancelled && status != noShow;

  static bool patientCanCancel(String status) => status == pending || status == confirmed;
}

/// Jadwal praktik dokter satu hari, jam dalam format "HH:mm".
class DaySchedule {
  final String start;
  final String end;
  const DaySchedule(this.start, this.end);

  Map<String, String> toMap() => {'start': start, 'end': end};

  static DaySchedule? fromMap(Object? m) {
    if (m is! Map) return null;
    final s = m['start'], e = m['end'];
    if (s is! String || e is! String || parseHm(s) == null || parseHm(e) == null) return null;
    return DaySchedule(s, e);
  }
}

/// "08:30" -> 510 menit. null jika format salah.
int? parseHm(String hm) {
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(hm);
  if (m == null) return null;
  return int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

String formatHm(int minutes) => '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// Slot jam yang dibangkitkan dari jadwal [day] dengan durasi [slotMinutes].
/// Slot terakhir harus selesai <= jam tutup.
List<String> generateSlots(DaySchedule? day, int slotMinutes) {
  if (day == null || slotMinutes <= 0) return const [];
  final start = parseHm(day.start)!, end = parseHm(day.end)!;
  return [for (var t = start; t + slotMinutes <= end; t += slotMinutes) formatHm(t)];
}

/// Slot yang masih bisa dipesan: dari jadwal, dikurangi yang [taken],
/// dan untuk hari ini dikurangi jam yang sudah lewat relatif ke [now].
List<String> availableSlots({
  required DaySchedule? day,
  required int slotMinutes,
  required DateTime date,
  required Set<String> taken,
  required DateTime now,
}) {
  final isToday = date.year == now.year && date.month == now.month && date.day == now.day;
  final nowMin = now.hour * 60 + now.minute;
  return generateSlots(day, slotMinutes).where((s) => !taken.contains(s) && (!isToday || parseHm(s)! > nowMin)).toList();
}

/// Kunci hari jadwal: 1=Senin ... 7=Minggu (sesuai DateTime.weekday).
String weekdayKey(DateTime d) => d.weekday.toString();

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

/// "2026-12-10"
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String key) => DateTime.parse(key);

/// ID dokumen kunci slot: tidak boleh mengandung "/" atau ":".
String slotKey(String doctorId, String date, String time) => '${doctorId}_${date}_${time.replaceAll(':', '')}';

String formatMrn(int n) => 'RM-${n.toString().padLeft(6, '0')}';

String formatInvoiceNumber(DateTime d, int n) => 'INV-${dateKey(d).replaceAll('-', '')}-${n.toString().padLeft(3, '0')}';

/// Kode klinik 6 karakter tanpa huruf/angka yang mirip (0/O, 1/I/L).
String generateClinicCode([Random? rnd]) {
  const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = rnd ?? Random.secure();
  return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
}

String normalizeClinicCode(String input) => input.trim().toUpperCase();

/// Item tagihan.
class InvoiceItem {
  final String name;
  final int price; // rupiah, integer agar tidak ada error pembulatan
  final int qty;
  const InvoiceItem({required this.name, required this.price, this.qty = 1});

  int get subtotal => price * qty;

  Map<String, dynamic> toMap() => {'name': name, 'price': price, 'qty': qty};

  factory InvoiceItem.fromMap(Map<String, dynamic> m) =>
      InvoiceItem(name: m['name'] as String? ?? '', price: (m['price'] as num?)?.toInt() ?? 0, qty: (m['qty'] as num?)?.toInt() ?? 1);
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

const paymentMethods = {'cash': 'Tunai', 'transfer': 'Transfer Bank', 'qris': 'QRIS', 'debit': 'Kartu Debit', 'insurance': 'Asuransi'};

/// Umur dalam tahun penuh.
int? ageOn(DateTime? birth, DateTime now) {
  if (birth == null) return null;
  var age = now.year - birth.year;
  if (now.month < birth.month || (now.month == birth.month && now.day < birth.day)) age--;
  return age;
}
