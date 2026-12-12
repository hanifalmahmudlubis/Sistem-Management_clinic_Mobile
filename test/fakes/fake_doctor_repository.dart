import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/wib.dart';
import 'package:klinikku/data/doctor_repository.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:klinikku/models/doctor_work.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/models/record.dart';

/// Meniru aturan server: call_next/skip/submit hanya untuk dokter aktif, rekam medis sekali kirim dan tidak berubah,
/// jendela data pasien 24 jam, dan batas isian.
class FakeDoctorRepository implements DoctorRepository {
  DoctorProfile profile = const DoctorProfile(
    id: 'd1',
    name: 'dr. Andalas',
    status: DoctorStatus.approved,
    clinicApproved: true,
  );
  List<QueueEntry> queue = [];

  /// Keluhan dan profil kesehatan menurut id janji.
  final Map<String, String> complaints = {};
  final Map<String, HealthProfile> health = {};
  List<MedicalRecord> records = [];
  DoctorSchedule scheduleData = const DoctorSchedule();

  final List<String> calls = [];
  final List<Map<String, Object?>> payloads = [];

  /// Galat berikutnya untuk submitRecord / addAddendum / callNext (sekali pakai).
  Object? failNext;
  int _seq = 0;

  void _guard() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  void _requireActive() {
    if (!profile.isActive) throw businessError('forbidden');
  }

  int _idx(String id) => queue.indexWhere((e) => e.id == id);

  void _replace(String id, {String? status, int? pos, DateTime? completedAt}) {
    final i = _idx(id);
    final e = queue[i];
    queue[i] = QueueEntry(
      id: e.id,
      patientName: e.patientName,
      startsAt: e.startsAt,
      status: status ?? e.status,
      queueNo: e.queueNo,
      queuePos: pos ?? e.queuePos,
      isWalkIn: e.isWalkIn,
      completedAt: completedAt ?? e.completedAt,
    );
  }

  @override
  Future<DoctorProfile> me() async => profile;

  @override
  Future<DoctorQueue> todayQueue(DateTime now) async {
    calls.add('todayQueue');
    return DoctorQueue(profile.isActive ? List.of(queue) : const []);
  }

  @override
  Future<String?> callNext() async {
    calls.add('callNext');
    _guard();
    _requireActive();
    if (queue.any((e) => e.status == 'in_progress')) {
      throw businessError('still_in_progress');
    }
    final waiting = DoctorQueue(queue).waiting;
    if (waiting.isEmpty) return null;
    _replace(waiting.first.id, status: 'in_progress');
    return waiting.first.id;
  }

  @override
  Future<void> skip(String appointmentId) async {
    calls.add('skip:$appointmentId');
    _requireActive();
    final i = _idx(appointmentId);
    if (i < 0) throw businessError('not_found');
    if (queue[i].status != 'checked_in' && queue[i].status != 'in_progress') {
      throw businessError('invalid_transition');
    }
    final maxPos = queue.map((e) => e.queuePos ?? 0).fold(0, (a, b) => a > b ? a : b);
    _replace(appointmentId, status: 'checked_in', pos: maxPos + 1);
  }

  @override
  Future<PatientView> patient(String appointmentId, DateTime now) async {
    calls.add('patient:$appointmentId');
    final i = _idx(appointmentId);
    if (i < 0 || !profile.isActive) throw businessError('not_found');
    final e = queue[i];
    if (!patientWindowOpen(e.status, e.completedAt, now)) {
      return PatientView(appointment: e, windowOpen: false);
    }
    return PatientView(
      appointment: e,
      windowOpen: true,
      complaint: complaints[appointmentId],
      health: health[appointmentId],
    );
  }

  @override
  Future<String> submitRecord(String appointmentId, RecordDraft draft) async {
    calls.add('submit:$appointmentId');
    _guard();
    _requireActive();
    final i = _idx(appointmentId);
    if (i < 0) throw businessError('not_found');
    final e = queue[i];
    if (e.status == 'completed') throw businessError('already_completed');
    if (e.status != 'in_progress') throw businessError('invalid_transition');
    final p = draft.toPayload();
    payloads.add(p);
    bool tooLong(String v, int max) => v.runes.length > max;
    if ([
          draft.subjective,
          draft.objective,
          draft.plan,
          draft.patientNote,
          draft.assessment,
        ].any((v) => tooLong(v.trim(), recordTextMax)) ||
        draft.prescriptions.length > rxMax ||
        draft.prescriptions.any(
          (r) =>
              tooLong(r.name.trim(), rxNameMax) ||
              tooLong(r.dose.trim(), rxDoseMax) ||
              tooLong(r.instructions.trim(), rxInstructionsMax),
        )) {
      throw businessError('invalid_payload');
    }
    if (draft.assessment.trim().isEmpty) {
      throw businessError('assessment_required');
    }
    final id = 'r${++_seq}';
    records = [
      MedicalRecord(
        id: id,
        appointmentId: appointmentId,
        patientName: e.patientName,
        doctorName: profile.name,
        clinicName: 'Klinik Uji',
        subjective: draft.subjective.trim().isEmpty ? null : draft.subjective.trim(),
        objective: draft.objective.trim().isEmpty ? null : draft.objective.trim(),
        assessment: draft.assessment.trim(),
        plan: draft.plan.trim().isEmpty ? null : draft.plan.trim(),
        prescriptions: [
          for (final r in draft.prescriptions)
            if (r.name.trim().isNotEmpty)
              PrescriptionLine(name: r.name.trim(), dose: r.dose.trim(), instructions: r.instructions.trim()),
        ],
        patientNote: draft.patientNote.trim().isEmpty ? null : draft.patientNote.trim(),
        createdAt: DateTime.utc(2026, 12, 11, 3),
      ),
      ...records,
    ];
    _replace(appointmentId, status: 'completed', completedAt: DateTime.utc(2026, 12, 11, 3));
    return id;
  }

  @override
  Future<List<MedicalRecord>> myRecords({String query = '', DateTime? day}) async {
    calls.add('myRecords:$query:${day == null ? '' : isoDate(day)}');
    final q = query.trim().toLowerCase();
    return [
      for (final r in records)
        if ((q.isEmpty || r.patientName.toLowerCase().contains(q)) && (day == null || wibDay(r.createdAt) == day)) r,
    ];
  }

  @override
  Future<MedicalRecord> record(String id) async {
    final i = records.indexWhere((r) => r.id == id);
    if (i < 0) throw businessError('not_found');
    return records[i];
  }

  @override
  Future<void> addAddendum(String recordId, String body) async {
    calls.add('addendum:$recordId');
    _guard();
    _requireActive();
    final i = records.indexWhere((r) => r.id == recordId);
    if (i < 0) throw businessError('not_found');
    final b = body.trim();
    if (b.isEmpty || b.runes.length > recordTextMax) {
      throw businessError('invalid_payload');
    }
    final r = records[i];
    if (r.addenda.length >= 20) throw businessError('addendum_limit');
    records[i] = MedicalRecord(
      id: r.id,
      appointmentId: r.appointmentId,
      patientName: r.patientName,
      doctorName: r.doctorName,
      clinicName: r.clinicName,
      subjective: r.subjective,
      objective: r.objective,
      assessment: r.assessment,
      plan: r.plan,
      prescriptions: r.prescriptions,
      patientNote: r.patientNote,
      createdAt: r.createdAt,
      addenda: [
        ...r.addenda,
        Addendum(body: b, createdAt: DateTime.utc(2026, 12, 11, 4)),
      ],
    );
  }

  @override
  Future<DoctorSchedule> schedule(String doctorId, DateTime today) async => scheduleData;
}
