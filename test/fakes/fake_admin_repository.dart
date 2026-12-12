import 'package:klinikku/data/admin_repository.dart';
import 'package:klinikku/models/admin.dart';
import 'package:klinikku/models/review.dart';
import 'package:klinikku/models/partner.dart';

const submittedClinic = OwnClinic(
  id: 'c1',
  status: ClinicStatus.submitted,
  name: 'Klinik Uji Sejahtera',
  kind: 'pratama',
  address: 'Jl. Uji No. 1',
  district: 'Medan Baru',
  phone: '0611234567',
  license: LicenseInfo(
    licenseNo: 'UJI/IZIN/1',
    nib: '9000000000001',
    pjName: 'dr. Uji PJ',
    pjSip: 'UJI/SIP/PJ',
    contactName: 'Uji Kontak',
    contactPhone: '081200000001',
    declared: true,
  ),
);

const pendingDoctor = StaffDoctor(
  id: 'd1',
  name: 'dr. Uji Dokter',
  specialtyId: 1,
  specialty: 'Umum',
  email: 'dokter@uji.test',
  sip: 'UJI/SIP/D1',
  status: DoctorStatus.pending,
);

/// Repositori admin palsu. Setiap panggilan tulis dicatat di [calls] (teks pendek) dan [decisions] (lengkap).
class FakeAdminRepository implements AdminRepository {
  AdminOverview overviewData = const AdminOverview(waiting: 3, approved: 5, suspended: 1);
  AdminQueue queue = const AdminQueue(
    clinics: [ClinicSummary(id: 'c1', name: 'Klinik Uji Sejahtera', district: 'Medan Baru', status: ClinicStatus.submitted)],
    changes: [QueueChange(id: 'ch1', clinicId: 'c2', clinicName: 'Klinik Mapan')],
    doctors: [QueueDoctor(id: 'd1', name: 'dr. Uji Dokter', clinicName: 'Klinik Mapan')],
  );
  List<ClinicSummary> clinicList = const [
    ClinicSummary(id: 'c1', name: 'Klinik Uji Sejahtera', district: 'Medan Baru', status: ClinicStatus.submitted),
    ClinicSummary(id: 'c2', name: 'Klinik Mapan', district: 'Medan Petisah', status: ClinicStatus.approved),
    ClinicSummary(id: 'c3', name: 'Klinik Beku', district: 'Medan Area', status: ClinicStatus.suspended),
  ];
  ClinicFile file = const ClinicFile(clinic: submittedClinic);
  DoctorFile doctorData = const DoctorFile(doctor: pendingDoctor, clinicId: 'c2', clinicName: 'Klinik Mapan');
  List<AuditEntry> log = [];
  List<AbuseReport> reports = [];

  final calls = <String>[];
  final decisions = <Map<String, Object?>>[];
  Object? failWith;

  void _fail() {
    final f = failWith;
    if (f != null) throw f;
  }

  void _write(String call, Map<String, Object?> detail) {
    calls.add(call);
    _fail();
    decisions.add({'call': call, ...detail});
  }

  @override
  Future<AdminOverview> overview() async {
    calls.add('overview');
    _fail();
    return overviewData;
  }

  @override
  Future<AdminQueue> pending() async {
    calls.add('pending');
    _fail();
    return queue;
  }

  @override
  Future<List<ClinicSummary>> clinics({ClinicStatus? status}) async {
    calls.add('clinics:${status?.name ?? 'all'}');
    _fail();
    return [
      for (final c in clinicList)
        if (status == null || c.status == status) c,
    ];
  }

  @override
  Future<ClinicFile> clinicFile(String id) async {
    calls.add('clinicFile:$id');
    _fail();
    return file;
  }

  @override
  Future<DoctorFile> doctorFile(String id) async {
    calls.add('doctorFile:$id');
    _fail();
    return doctorData;
  }

  @override
  Future<void> decideClinic(String id, ClinicDecision decision, {String? reason, ClinicChecks? checks}) async =>
      _write('decideClinic', {'id': id, 'decision': decision.db, 'reason': reason, 'checks': checks?.toJson()});

  @override
  Future<void> decideChange(String changeId, {required bool approve, String? reason}) async =>
      _write('decideChange', {'id': changeId, 'approve': approve, 'reason': reason});

  @override
  Future<void> decideDoctor(String id, {required bool approve, String? reason}) async =>
      _write('decideDoctor', {'id': id, 'approve': approve, 'reason': reason});

  @override
  Future<void> suspend(String clinicId, String reason) async => _write('suspend', {'id': clinicId, 'reason': reason});

  @override
  Future<void> reactivate(String clinicId, String reason) async =>
      _write('reactivate', {'id': clinicId, 'reason': reason});

  @override
  Future<void> addNote(String target, String targetId, String note) async =>
      _write('addNote', {'target': target, 'id': targetId, 'note': note});

  @override
  Future<List<AbuseReport>> openReports() async {
    calls.add('openReports');
    _fail();
    return reports.where((r) => r.isOpen).toList();
  }

  @override
  Future<void> resolveReport(String id, String action, {String? note}) async {
    _write('resolveReport', {'id': id, 'action': action, 'note': note});
    reports = [
      for (final r in reports)
        if (r.id != id) r,
    ];
  }

  @override
  Future<List<AuditEntry>> auditLog({int offset = 0}) async {
    calls.add('auditLog:$offset');
    _fail();
    return log.skip(offset).take(auditPageSize).toList();
  }
}
