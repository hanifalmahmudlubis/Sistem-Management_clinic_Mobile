import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/wib.dart';
import 'session.dart' show Session;

/// Penyimpanan pilihan janji. Hanya tiga nilai (dokter, tanggal, jam); keluhan tidak pernah lewat sini.
abstract class DraftStore {
  Future<Map<String, String>> read();
  Future<void> write(Map<String, String> values);
  Future<void> clear();
}

const _kDoctor = 'booking_draft.doctor';
const _kDate = 'booking_draft.date';
const _kStarts = 'booking_draft.starts_at';

class PrefsDraftStore implements DraftStore {
  @override
  Future<Map<String, String>> read() async {
    final p = await SharedPreferences.getInstance();
    return {for (final k in [_kDoctor, _kDate, _kStarts]) if (p.getString(k) != null) k: p.getString(k)!};
  }

  @override
  Future<void> write(Map<String, String> values) async {
    final p = await SharedPreferences.getInstance();
    for (final e in values.entries) {
      await p.setString(e.key, e.value);
    }
  }

  @override
  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    for (final k in [_kDoctor, _kDate, _kStarts]) {
      await p.remove(k);
    }
  }
}

class MemoryDraftStore implements DraftStore {
  final Map<String, String> values = {};
  @override
  Future<Map<String, String>> read() async => Map.of(values);
  @override
  Future<void> write(Map<String, String> v) async => values.addAll(v);
  @override
  Future<void> clear() async => values.clear();
}

/// Pilihan janji yang bertahan melewati login dan muat ulang aplikasi (alur OAuth web).
/// Keluhan hanya di memori: tidak ditulis ke disk dan hilang saat aplikasi dimuat ulang.
class BookingDraft extends ChangeNotifier {
  BookingDraft({DraftStore? store, DateTime Function()? clock})
    : _store = store ?? PrefsDraftStore(),
      _clock = clock ?? DateTime.now;

  final DraftStore _store;
  final DateTime Function() _clock;

  String? doctorId;
  DateTime? date; // tanggal murni WIB
  DateTime? startsAt;
  String complaint = '';

  bool get hasChoice => doctorId != null;

  Session? _session;
  String? _owner;

  /// Mengosongkan draf (termasuk keluhan di memori) setiap kali sesi menjadi tamu atau berganti pemilik akun.
  /// Tamu yang memilih lalu masuk (tanpa pemilik -> pemilik) tidak dikosongkan.
  void attach(Session session) {
    _session?.removeListener(_onSession);
    _session = session..addListener(_onSession);
    _owner = session.account?.id;
  }

  void _onSession() {
    final id = _session?.account?.id;
    if (id == _owner) return;
    final hadOwner = _owner != null;
    _owner = id;
    if (hadOwner) clear();
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    super.dispose();
  }

  /// Memuat pilihan tersimpan. Pilihan yang rusak atau jamnya sudah lewat dibuang.
  Future<void> restore() async {
    Map<String, String> saved;
    try {
      saved = await _store.read();
    } catch (_) {
      return;
    }
    final id = saved[_kDoctor];
    final day = parseIsoDate(saved[_kDate]);
    final starts = DateTime.tryParse(saved[_kStarts] ?? '')?.toUtc();
    if (id == null || id.isEmpty || day == null || starts == null || !starts.isAfter(_clock())) {
      if (saved.isNotEmpty) await _safeClear();
      return;
    }
    doctorId = id;
    date = day;
    startsAt = starts;
    notifyListeners();
  }

  /// Menyimpan pilihan. [startsAt] boleh null (baru memilih tanggal): yang tersimpan hanya dokter dan tanggal.
  Future<void> select({required String doctorId, required DateTime date, DateTime? startsAt}) async {
    this.doctorId = doctorId;
    this.date = date;
    this.startsAt = startsAt;
    notifyListeners();
    if (startsAt == null) {
      await _safeClear();
      return;
    }
    try {
      await _store.write({_kDoctor: doctorId, _kDate: isoDate(date), _kStarts: startsAt.toUtc().toIso8601String()});
    } catch (_) {}
  }

  void setComplaint(String value) => complaint = value;

  /// Menghapus semuanya (setelah janji dibuat atau dibatalkan pengguna).
  void clear() {
    doctorId = null;
    date = null;
    startsAt = null;
    complaint = '';
    notifyListeners();
    _safeClear();
  }

  Future<void> _safeClear() async {
    try {
      await _store.clear();
    } catch (_) {}
  }
}
