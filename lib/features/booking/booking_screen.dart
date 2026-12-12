import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/safe_next.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';
import '../../state/booking_draft.dart';
import '../../state/reminder_sync.dart';
import '../../state/session.dart';
import '../auth/auth_widgets.dart';
import 'slot_picker.dart';

/// Lokasi layar membuat janji yang membawa pilihan (dipakai juga sebagai `next` sesudah masuk).
String bookingLocation({required String doctorId, DateTime? date, DateTime? startsAt, bool confirm = false}) => Uri(
  path: confirm ? '/janji/baru' : '/janji/pilih',
  queryParameters: {
    'dokter': doctorId,
    if (date != null) 'tanggal': isoDate(date),
    if (startsAt != null) 'jam': startsAt.toUtc().toIso8601String(),
  },
).toString();

/// Memilih dokter-tanggal-jam, lalu (setelah masuk) mengisi keluhan dan mengonfirmasi.
/// Tamu boleh memilih; tombol "Buat janji" mengantar ke masuk dan kembali dengan pilihan utuh.
class BookingScreen extends StatefulWidget {
  final String? doctorId;
  final DateTime? date;
  final DateTime? startsAt;
  final DateTime Function()? clock;
  const BookingScreen({super.key, this.doctorId, this.date, this.startsAt, this.clock});

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> with SlotLoading<BookingScreen> {
  late final BookingDraft _draft;
  final _complaint = TextEditingController();
  String? _doctorId;
  late DateTime _day;
  DateTime? _startsAt;
  Future<BookingTarget>? _target;
  String? _error;
  String? _notice;
  bool _maybeSent = false; // `book` terakhir terputus tanpa jawaban: periksa dulu sebelum mencoba lagi

  DateTime get _now => (widget.clock ?? DateTime.now)();
  DateTime get _today => wibDay(_now);

  @override
  void initState() {
    super.initState();
    _draft = context.read<BookingDraft>();
    // Pilihan dari alamat menang; tanpa alamat, pakai draf (mis. kembali dari muat ulang OAuth).
    final fromUrl = widget.doctorId != null;
    _doctorId = widget.doctorId ?? _draft.doctorId;
    final sameDoctor = _doctorId != null && (!fromUrl || _draft.doctorId == _doctorId);
    final date = widget.date ?? (sameDoctor ? _draft.date : null);
    _startsAt = widget.startsAt ?? (sameDoctor && (widget.date == null || widget.date == _draft.date) ? _draft.startsAt : null);
    _day = date != null && !date.isBefore(_today) ? date : _today;
    if (_startsAt != null && wibDay(_startsAt!) != _day) _startsAt = null;
    _complaint.text = _draft.complaint;
    _draft.addListener(_onDraft);
    if (_doctorId != null) {
      _target = context.read<PatientRepository>().bookingTarget(_doctorId!);
      loadSlots(_doctorId!, _day);
    }
  }

  // Draf dikosongkan dari luar (keluar atau ganti akun): keluhan di kolom ikut hilang.
  void _onDraft() {
    if (_draft.complaint.isEmpty && _complaint.text.isNotEmpty) _complaint.clear();
  }

  @override
  void dispose() {
    _draft.removeListener(_onDraft);
    _complaint.dispose();
    super.dispose();
  }

  @override
  void onSlotsLoaded(List<Slot>? list) {
    if (list == null || _startsAt == null) return;
    if (!list.any((s) => s.startsAt == _startsAt)) {
      setState(() {
        _startsAt = null;
        _notice = 'Jam pilihan Anda sudah tidak tersedia. Pilih jam lain.';
      });
    }
  }

  void _pickDay(DateTime d) {
    if (d == _day) return;
    setState(() {
      _day = d;
      _startsAt = null;
      _error = null;
      _notice = null;
    });
    _draft.select(doctorId: _doctorId!, date: d);
    loadSlots(_doctorId!, d);
  }

  void _pickSlot(Slot s) {
    setState(() {
      _startsAt = s.startsAt;
      _error = null;
      _notice = null;
    });
    _draft.select(doctorId: _doctorId!, date: _day, startsAt: s.startsAt);
  }

  void _toSignIn() {
    context.go(signInLocation(bookingLocation(doctorId: _doctorId!, date: _day, startsAt: _startsAt, confirm: true)));
  }

  Future<void> _confirm() async {
    final repo = context.read<PatientRepository>();
    final doctorId = _doctorId!;
    final starts = _startsAt!;
    final complaint = _complaint.text.trim();
    setState(() {
      _error = null;
      _notice = null;
    });
    try {
      if (_maybeSent) {
        // Jawaban sebelumnya hilang: jangan membuat janji kedua bila yang pertama ternyata sudah masuk.
        final existing = await repo.findMyAppointmentAt(doctorId, starts);
        if (existing != null) return _done(existing.id);
      }
      final id = await repo.book(doctorId: doctorId, startsAt: starts, complaint: complaint.isEmpty ? null : complaint);
      _done(id);
    } catch (e) {
      if (!mounted) return;
      final err = toAppException(e);
      if (err.code == 'slot_taken') {
        _maybeSent = false;
        setState(() {
          _startsAt = null;
          _error = err.message;
        });
        loadSlots(doctorId, _day); // keluhan tetap di kolomnya
      } else if (err.code == 'offline' || err.code == 'unknown') {
        _maybeSent = true;
        setState(() => _error = '${err.message} Isian Anda tetap tersimpan di layar ini. Sebelum mencoba lagi, kami memeriksa apakah janji sudah tercatat.');
      } else {
        setState(() => _error = err.message);
      }
    }
  }

  void _done(String id) {
    _draft.clear();
    if (!mounted) return;
    // Izin notifikasi diminta sesudah booking pertama yang berhasil; tanpa penyedia (tes) tidak melakukan apa pun.
    unawaited(context.read<ReminderSync?>()?.afterBooking() ?? Future<void>.value());
    context.go('/janji/selesai/$id');
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<Session>().stage == SessionStage.ready;
    return Scaffold(
      appBar: AppBar(title: Text(signedIn ? 'Konfirmasi janji' : 'Buat janji')),
      body: SafeArea(
        child: _doctorId == null
            ? MessageView(
                icon: Icons.event_outlined,
                title: 'Pilih dokter dulu',
                message: 'Buka halaman klinik, lalu pilih "Buat janji" pada dokter yang Anda tuju.',
                actionLabel: 'Cari klinik',
                onAction: () => context.go('/cari'),
              )
            : ContentWidth(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(Gap.edge, Gap.sm, Gap.edge, Gap.xxl),
                  children: [
                    FutureBuilder<BookingTarget>(
                      future: _target,
                      builder: (context, snap) => AsyncView<BookingTarget>(
                        snapshot: snap,
                        onRetry: () => setState(() {
              _target = context.read<PatientRepository>().bookingTarget(_doctorId!);
            }),
                        builder: (context, t) => _TargetCard(target: t),
                      ),
                    ),
                    const SizedBox(height: Gap.xl),
                    SlotPicker(
                      today: _today,
                      day: _day,
                      onDay: _pickDay,
                      slots: slots,
                      selected: _startsAt,
                      onSlot: _pickSlot,
                      onRetry: () => loadSlots(_doctorId!, _day),
                    ),
                    if (_startsAt != null) ...[
                      const SizedBox(height: Gap.lg),
                      Text(
                        '${formatWibDateLong(_startsAt!)}, pukul ${formatWibTime(_startsAt!)} WIB',
                        key: const Key('choice-summary'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                    if (_notice != null) ...[
                      const SizedBox(height: Gap.md),
                      Text(_notice!, key: const Key('notice')),
                    ],
                    const SizedBox(height: Gap.xl),
                    if (signedIn) ...[
                      TextField(
                        key: const Key('complaint'),
                        controller: _complaint,
                        maxLength: 1000,
                        maxLines: 4,
                        minLines: 2,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: _draft.setComplaint,
                        decoration: const InputDecoration(
                          labelText: 'Keluhan (opsional)',
                          helperText: 'Hanya dibaca dokter Anda. Tidak disimpan di perangkat ini.',
                          helperMaxLines: 3,
                        ),
                      ),
                      const SizedBox(height: Gap.md),
                    ],
                    ErrorText(_error),
                    PrimaryButton(
                      key: const Key('confirm'),
                      label: signedIn ? 'Konfirmasi janji' : 'Buat janji',
                      icon: Icons.event_available_outlined,
                      onPressed: _startsAt == null ? null : (signedIn ? _confirm : () async => _toSignIn()),
                    ),
                    if (!signedIn)
                      Padding(
                        padding: const EdgeInsets.only(top: Gap.sm),
                        child: Text(
                          'Anda akan diminta masuk dulu. Pilihan jam ini tetap tersimpan.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _TargetCard extends StatelessWidget {
  final BookingTarget target;
  const _TargetCard({required this.target});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsTile(target.clinicName),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(target.doctorName, style: t.textTheme.titleMedium),
                if (target.specialty.isNotEmpty)
                  Text(target.specialty, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                const SizedBox(height: Gap.xs),
                IconText(Icons.local_hospital_outlined, target.clinicName),
                const SizedBox(height: Gap.xs),
                IconText(Icons.payments_outlined, 'Biaya ${formatRupiah(target.fee)}'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
