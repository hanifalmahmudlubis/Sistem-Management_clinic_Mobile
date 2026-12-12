import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/appointment.dart';
import 'wib.dart';

/// Pengingat janji yang dijadwalkan di perangkat (tanpa push server). Teks sengaja tidak memuat keluhan,
/// spesialis, diagnosis, maupun nama klinik: notifikasi muncul di layar kunci.
class Reminder {
  /// Id notifikasi yang stabil (turunan id janji + jenis), sehingga jadwal ulang menimpa dan batal menghapusnya.
  final int id;
  final String appointmentId;

  /// Saat tampil (UTC).
  final DateTime at;
  final String title;
  final String body;
  const Reminder({required this.id, required this.appointmentId, required this.at, required this.title, required this.body});
}

const _reminderTitle = 'Pengingat janji';
const _footer = 'Cek status di aplikasi sebelum berangkat.';

/// FNV-1a 32 bit, hasilnya dipangkas ke 30 bit agar dua id per janji (x2, x2+1) tetap muat di int 32 bit bertanda.
int _stableBase(String appointmentId) {
  var h = 0x811c9dc5;
  for (final unit in appointmentId.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x3fffffff;
}

/// Pengingat untuk satu janji pada [now]: H-1 pukul 18.00 WIB dan 2 jam sebelum mulai. Hanya janji
/// `confirmed`/`checked_in`; waktu yang sudah lewat (atau tepat sekarang) dibuang.
List<Reminder> remindersFor(Appointment a, DateTime now) {
  if (a.status != 'confirmed' && a.status != 'checked_in') return const [];
  final start = a.startsAt.toUtc();
  final time = formatWibTime(start);
  final base = _stableBase(a.id) * 2;
  final day = wibDay(start);
  // 18.00 WIB = 11.00 UTC pada hari kalender sebelum hari janji (menurut WIB).
  final dayBefore = DateTime.utc(day.year, day.month, day.day - 1, 11);
  final candidates = [
    Reminder(
      id: base,
      appointmentId: a.id,
      at: dayBefore,
      title: _reminderTitle,
      body: 'Janji dengan ${a.doctorName} besok pukul $time. $_footer',
    ),
    Reminder(
      id: base + 1,
      appointmentId: a.id,
      at: start.subtract(const Duration(hours: 2)),
      title: _reminderTitle,
      body: 'Janji dengan ${a.doctorName} 2 jam lagi, pukul $time. $_footer',
    ),
  ];
  final n = now.toUtc();
  return [for (final r in candidates) if (r.at.isAfter(n)) r];
}

/// Menyelaraskan pengingat perangkat dengan daftar janji mendatang: yang tidak ada lagi dibatalkan,
/// yang berubah jam diganti (id sama), dan yang baru ditambahkan.
abstract class ReminderScheduler {
  /// false di web: pengingat tidak aktif dan layar akun mengatakannya.
  bool get supported;

  Future<void> sync(List<Appointment> upcoming);

  /// Meminta izin notifikasi sekali saja (setelah booking pertama yang berhasil, bukan saat aplikasi dibuka).
  Future<void> requestPermissionOnce();
}

/// Web: tidak ada penjadwalan lokal yang andal.
class NoopReminderScheduler implements ReminderScheduler {
  const NoopReminderScheduler();
  @override
  bool get supported => false;
  @override
  Future<void> sync(List<Appointment> upcoming) async {}
  @override
  Future<void> requestPermissionOnce() async {}
}

ReminderScheduler createReminderScheduler() => kIsWeb ? const NoopReminderScheduler() : LocalReminderScheduler();

const _askedKey = 'reminders_permission_asked';

/// Penjadwal lokal (flutter_local_notifications + zona waktu Asia/Jakarta). Semua galat ditelan: pengingat
/// hanya pelengkap dan tidak boleh mengganggu alur janji.
class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler({FlutterLocalNotificationsPlugin? plugin, DateTime Function()? clock})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
      _clock = clock ?? DateTime.now;

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;
  Future<void>? _ready;
  Future<void> _tail = Future.value();

  @override
  bool get supported => true;

  Future<void> _init() => _ready ??= () async {
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }();

  @override
  Future<void> sync(List<Appointment> upcoming) {
    // Berurutan: dua sinkronisasi serentak tidak boleh saling menimpa di tengah jalan.
    final job = _tail.then((_) => _run(upcoming));
    _tail = job.catchError((Object e) => debugPrint('Pengingat gagal disinkronkan: ${e.runtimeType}'));
    return _tail;
  }

  Future<void> _run(List<Appointment> upcoming) async {
    await _init();
    final desired = <int, Reminder>{};
    for (final a in upcoming) {
      for (final r in remindersFor(a, _clock())) {
        desired[r.id] = r;
      }
    }
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (!desired.containsKey(p.id)) await _plugin.cancel(id: p.id);
    }
    final jakarta = tz.getLocation('Asia/Jakarta');
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'appointment_reminders',
        'Pengingat janji',
        channelDescription: 'Pengingat sebelum jam janji dengan dokter',
        importance: Importance.high,
        priority: Priority.high,
        // Layar kunci menyembunyikan isi (nama dokter); plugin tidak menyediakan publicVersion.
        visibility: NotificationVisibility.private,
      ),
      iOS: DarwinNotificationDetails(),
    );
    for (final r in desired.values) {
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        scheduledDate: tz.TZDateTime.from(r.at, jakarta),
        notificationDetails: details,
        // Tidak butuh izin alarm tepat; pengingat boleh meleset beberapa menit.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> requestPermissionOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) ?? false) return;
      await prefs.setBool(_askedKey, true);
      await _init();
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);
    } catch (e) {
      debugPrint('Izin notifikasi gagal diminta: ${e.runtimeType}');
    }
  }
}
