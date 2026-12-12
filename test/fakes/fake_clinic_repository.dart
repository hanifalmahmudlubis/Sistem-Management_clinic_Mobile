import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/ops_logic.dart';
import 'package:klinikku/core/wib.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/models/clinic.dart';
import 'package:klinikku/models/clinic_ops.dart';
import 'package:klinikku/models/invoice.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/models/report.dart';

const approvedClinic = OwnClinic(
  id: 'c1',
  status: ClinicStatus.approved,
  name: 'Klinik Uji Sejahtera',
  kind: 'pratama',
  address: 'Jl. Uji No. 1',
  district: 'Medan Baru',
  phone: '0611234567',
  description: 'Klinik fiktif',
  openingHours: OpeningHours({
    1: [TimeRange('08:00', '12:00')],
  }),
  licenseExpiresOn: null,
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

/// Repositori klinik palsu: mencatat setiap panggilan di [calls], isian draf di [saves].
class FakeClinicRepository implements ClinicRepository {
  OwnClinic? clinic;
  final calls = <String>[];
  final saves = <Map<String, Object?>>[];
  final changes = <Map<String, Object?>>[];
  final profileUpdates = <Map<String, Object?>>[];
  List<StaffDoctor> doctorList = [];
  WeeklyHours sessions = {};
  String inviteCode = 'K7M2QXAB';
  String? acceptResult = 'accepted';
  Object? failWith;

  // --- Operasional: keadaan "server" palsu yang meniru aturan fungsi database ---
  /// Jumat 11 Desember 2026 10.00 WIB.
  DateTime now = DateTime.utc(2026, 12, 11, 3);
  List<ClinicAppointment> appts = [];
  Map<String, String> bookingCodes = {}; // id janji -> kode booking
  Set<String> patientCodes = {'PASIEN12'}; // kode pasien yang berlaku
  int wrongPatientCodeAttempts = 0;
  final timeOff = <TimeOffEntry>[];
  List<ServiceItem> serviceList = [];
  final invoiceList = <Invoice>[];
  final invoiceAppt = <String, String>{}; // id tagihan -> id janji
  final walkIns = <Map<String, Object?>>[];
  final checkedInCodes = <String>[]; // kode yang SAMPAI ke repositori
  List<ReportRow> reportRows = [];
  Future<void> Function()? beforeAction; // untuk menahan aksi (tes ketukan ganda)

  FakeClinicRepository({this.clinic});

  void _requireClinic() {
    if (clinic == null || clinic!.status != ClinicStatus.approved) throw businessError('forbidden');
  }

  DateTime get _today => wibDay(now);

  void _fail() {
    final f = failWith;
    if (f != null) throw f;
  }

  @override
  Future<OwnClinic?> myClinic() async {
    calls.add('myClinic');
    _fail();
    return clinic;
  }

  @override
  Future<String> startClinic({String? directoryId}) async {
    calls.add('startClinic:${directoryId ?? ''}');
    _fail();
    clinic ??= OwnClinic(id: 'c-new', status: ClinicStatus.draft, name: directoryId == null ? null : 'Klinik Direktori');
    return clinic!.id;
  }

  @override
  Future<void> saveDraft(Map<String, Object?> fields) async {
    calls.add('saveDraft');
    _fail();
    saves.add(Map.of(fields));
  }

  @override
  Future<void> submit() async {
    calls.add('submit');
    _fail();
    final c = clinic!;
    clinic = OwnClinic(id: c.id, status: ClinicStatus.submitted, name: c.name);
  }

  @override
  Future<void> requestChange(Map<String, Object?> fields) async {
    calls.add('requestChange');
    _fail();
    changes.add(Map.of(fields));
    final c = clinic!;
    clinic = OwnClinic(
      id: c.id,
      status: c.status,
      name: c.name,
      kind: c.kind,
      address: c.address,
      district: c.district,
      phone: c.phone,
      description: c.description,
      openingHours: c.openingHours,
      licenseExpiresOn: c.licenseExpiresOn,
      license: c.license,
      lastChange: ClinicChange(id: 'chg1', payload: Map.of(fields), status: 'pending'),
    );
  }

  @override
  Future<void> updateProfile(String clinicId, {String? description, WeeklyHours? openingHours}) async {
    calls.add('updateProfile');
    _fail();
    profileUpdates.add({
      'description': ?description,
      if (openingHours != null) 'opening_hours': weeklyToJson(openingHours),
    });
  }

  @override
  Future<List<StaffDoctor>> doctors(String clinicId) async {
    calls.add('doctors');
    _fail();
    return doctorList;
  }

  @override
  Future<String> addDoctor(Map<String, Object?> fields) async {
    calls.add('addDoctor:${fields['name']}');
    _fail();
    return 'd-new';
  }

  @override
  Future<void> updateDoctor(String id, Map<String, Object?> fields) async {
    calls.add('updateDoctor:$id:${fields.keys.join(',')}');
    _fail();
  }

  @override
  Future<void> setDoctorActive(String id, bool active) async {
    calls.add('setDoctorActive:$id:$active');
    _fail();
  }

  @override
  Future<String> createInvite(String doctorId) async {
    calls.add('createInvite:$doctorId');
    _fail();
    return inviteCode;
  }

  @override
  Future<WeeklyHours> doctorSessions(String doctorId) async {
    calls.add('doctorSessions:$doctorId');
    _fail();
    return sessions;
  }

  @override
  Future<void> saveDoctorSessions(String doctorId, WeeklyHours s) async {
    calls.add('saveDoctorSessions:$doctorId');
    _fail();
    // Meniru save_doctor_sessions: semua diperiksa dulu, lalu jadwal diganti sekaligus (atomik).
    final time = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');
    for (final e in s.entries) {
      if (e.key < 1 || e.key > 7) throw businessError('invalid_schedule');
      for (final r in e.value) {
        if (!time.hasMatch(r.start) || !time.hasMatch(r.end) || r.start.compareTo(r.end) >= 0) {
          throw businessError('invalid_schedule');
        }
      }
      for (var i = 0; i < e.value.length; i++) {
        for (var j = i + 1; j < e.value.length; j++) {
          final a = e.value[i], b = e.value[j];
          if (a.start.compareTo(b.end) < 0 && b.start.compareTo(a.end) < 0) throw businessError('schedule_overlap');
        }
      }
    }
    sessions = {for (final e in s.entries) e.key: List.of(e.value)};
  }

  @override
  Future<void> acceptInvite(String code) async {
    calls.add('acceptInvite:$code');
    _fail();
    if (acceptResult != 'accepted') throw businessError(acceptResult ?? 'invite_invalid');
  }

  // --- Operasional ---

  @override
  Future<List<ClinicAppointment>> appointmentsOn(String clinicId, DateTime day) async {
    calls.add('appointmentsOn:${isoDate(day)}');
    _fail();
    _requireClinic();
    return [for (final a in appts) if (wibDay(a.startsAt) == day) a]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Future<bool> hasUpcomingAppointments(String doctorId) async {
    calls.add('hasUpcoming:$doctorId');
    _fail();
    return appts.any((a) => a.doctorId == doctorId && (a.status == 'confirmed' || a.status == 'checked_in') && !a.startsAt.isBefore(now));
  }

  @override
  Future<String> checkIn(String code) async {
    calls.add('checkIn');
    _fail();
    _requireClinic();
    final clean = normalizeCode(code);
    checkedInCodes.add(clean);
    if (clean.isEmpty) throw businessError('invalid_code');
    final id = bookingCodes.entries.where((e) => e.value == clean).map((e) => e.key).firstOrNull;
    final a = appts.where((x) => x.id == id && !x.isWalkIn).firstOrNull;
    if (a == null) throw businessError('not_found');
    if (a.status != 'confirmed') throw businessError('invalid_transition');
    if (wibDay(a.startsAt) != _today) throw businessError('not_today');
    final next = appts.where((x) => x.doctorId == a.doctorId && x.queueNo != null).length + 1;
    appts = [for (final x in appts) x.id == a.id ? x.copyWith(status: 'checked_in', queueNo: next) : x];
    return a.id;
  }

  @override
  Future<String> addWalkIn({
    required String doctorId,
    required String name,
    required String phone,
    String? patientCode,
  }) async {
    calls.add('addWalkIn:$doctorId');
    _fail();
    _requireClinic();
    final d = doctorList.where((x) => x.id == doctorId).firstOrNull;
    if (d == null) throw businessError('forbidden');
    if (d.status != DoctorStatus.approved) throw businessError('not_bookable');
    final n = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (n.length < 2 || n.length > 100) throw businessError('invalid_name');
    final p = phone.replaceAll(RegExp(r'[\s\-().]'), '');
    if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(p)) throw businessError('invalid_phone');
    final code = patientCode == null ? '' : normalizeCode(patientCode);
    Object? result = 'walkin-${walkIns.length + 1}'; // yang dikembalikan fungsi database
    if (code.isNotEmpty) {
      if (wrongPatientCodeAttempts >= 10) throw businessError('too_many_attempts');
      if (patientCodes.contains(code)) {
        patientCodes = {...patientCodes}..remove(code);
      } else {
        wrongPatientCodeAttempts++;
        result = null; // seperti server: NULL, bukan galat
      }
    }
    final id = walkInResult(result, hadPatientCode: code.isNotEmpty);
    walkIns.add({'doctor': doctorId, 'name': n, 'phone': p, 'code': code.isEmpty ? null : code});
    final queue = appts.where((x) => x.doctorId == doctorId && x.queueNo != null).length + 1;
    appts = [
      ...appts,
      ClinicAppointment(
        id: id,
        doctorId: doctorId,
        doctorName: d.name,
        patientName: n,
        patientPhone: p,
        startsAt: now,
        endsAt: now.add(Duration(minutes: d.slotMinutes)),
        status: 'checked_in',
        isWalkIn: true,
        queueNo: queue,
      ),
    ];
    return id;
  }

  ClinicAppointment _own(String id) {
    final a = appts.where((x) => x.id == id).firstOrNull;
    if (a == null) throw businessError('not_found');
    return a;
  }

  void _replace(ClinicAppointment a) => appts = [for (final x in appts) x.id == a.id ? a : x];

  Object? replyError;

  @override
  Future<void> replyReview(String reviewId, String reply) async {
    calls.add('replyReview:$reviewId:${reply.trim()}');
    final e = replyError;
    if (e != null) throw e;
  }

  @override
  Future<void> clinicCancel(String appointmentId, String reason) async {
    calls.add('clinicCancel:$appointmentId');
    _fail();
    _requireClinic();
    final a = _own(appointmentId);
    final r = reason.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (r.isEmpty) throw businessError('reason_required');
    if (r.length > 300) throw businessError('invalid_payload');
    if (!a.cancellable) throw businessError('invalid_transition');
    _replace(a.copyWith(status: 'cancelled', cancelReason: r));
  }

  @override
  Future<void> markNoShow(String appointmentId) async {
    calls.add('markNoShow:$appointmentId');
    _fail();
    _requireClinic();
    final a = _own(appointmentId);
    if (a.status != 'confirmed' || a.isWalkIn) throw businessError('invalid_transition');
    if (!canMarkNoShow(a.startsAt, now)) throw businessError('too_early');
    _replace(a.copyWith(status: 'no_show'));
  }

  bool _conflicts(ClinicAppointment a, String doctorId, DateTime from, DateTime to) {
    final day = wibDay(a.startsAt);
    return a.doctorId == doctorId &&
        (a.status == 'confirmed' || a.status == 'checked_in') &&
        !day.isBefore(from) &&
        !day.isAfter(to);
  }

  @override
  Future<List<ClinicAppointment>> timeOffConflicts(String doctorId, DateTime from, DateTime to) async {
    calls.add('timeOffConflicts:$doctorId:${isoDate(from)}:${isoDate(to)}');
    _fail();
    _requireClinic();
    if (!doctorList.any((d) => d.id == doctorId)) throw businessError('forbidden');
    return [for (final a in appts) if (_conflicts(a, doctorId, from, to)) a]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Future<List<TimeOffEntry>> timeOffList(String clinicId, {required DateTime today}) async {
    calls.add('timeOffList');
    _fail();
    return [for (final t in timeOff) if (!t.to.isBefore(today)) t];
  }

  @override
  Future<String> addTimeOff({
    required String doctorId,
    required DateTime from,
    required DateTime to,
    String? note,
    required bool cancelConflicts,
  }) async {
    calls.add('addTimeOff:$doctorId:${isoDate(from)}:${isoDate(to)}:cancel=$cancelConflicts');
    _fail();
    _requireClinic();
    final d = doctorList.where((x) => x.id == doctorId).firstOrNull;
    if (d == null) throw businessError('forbidden');
    if (to.isBefore(from) || from.isBefore(_today) || to.isAfter(_today.add(const Duration(days: 366)))) {
      throw businessError('invalid_date');
    }
    if ((note ?? '').trim().length > 200) throw businessError('invalid_payload');
    final hit = [for (final a in appts) if (_conflicts(a, doctorId, from, to)) a];
    if (hit.isNotEmpty && !cancelConflicts) throw businessError('has_conflicts');
    for (final a in hit) {
      _replace(a.copyWith(status: 'cancelled', cancelReason: 'Dokter cuti'));
    }
    final id = 'off-${timeOff.length + 1}';
    timeOff.add(TimeOffEntry(id: id, doctorId: doctorId, doctorName: d.name, from: from, to: to, note: note));
    return id;
  }

  @override
  Future<List<ServiceItem>> services(String clinicId) async {
    calls.add('services');
    _fail();
    return [...serviceList]..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<void> saveService({
    String? id,
    required String clinicId,
    required String name,
    required int price,
    required bool active,
  }) async {
    calls.add('saveService:${id ?? 'baru'}:$name:$price:$active');
    _fail();
    _requireClinic();
    final tidy = name.trim();
    if (name.length > 100 || tidy.length < 2 || tidy.length > 100 || RegExp(r'[\x00-\x1F\x7F]').hasMatch(name)) {
      throw businessError('invalid_service');
    }
    if (price < 0 || price > 100000000) throw businessError('invalid_service');
    if (serviceList.any((s) => s.id != id && s.name.trim().toLowerCase() == tidy.toLowerCase())) {
      throw businessError('service_duplicate');
    }
    if (id == null) {
      if (serviceList.length >= 200) throw businessError('service_limit');
      serviceList = [...serviceList, ServiceItem(id: 's${serviceList.length + 1}', name: name, price: price, active: active)];
    } else {
      if (!serviceList.any((s) => s.id == id)) throw businessError('forbidden');
      serviceList = [for (final s in serviceList) s.id == id ? ServiceItem(id: id, name: name, price: price, active: active) : s];
    }
  }

  @override
  Future<List<Invoice>> invoices(String clinicId) async {
    calls.add('invoices');
    _fail();
    return [...invoiceList.reversed];
  }

  @override
  Future<Invoice> invoice(String id) async {
    calls.add('invoice:$id');
    _fail();
    final i = invoiceList.where((x) => x.id == id).firstOrNull;
    if (i == null) throw businessError('not_found');
    return i;
  }

  @override
  Future<List<ClinicAppointment>> invoiceCandidates(String clinicId, {required DateTime now}) async {
    calls.add('invoiceCandidates');
    _fail();
    final billed = {
      for (final i in invoiceList) if (i.status != 'void') invoiceAppt[i.id],
    };
    return [for (final a in appts) if (a.billable && !billed.contains(a.id)) a];
  }

  Invoice _invoice(String id) {
    final i = invoiceList.where((x) => x.id == id).firstOrNull;
    if (i == null) throw businessError('not_found');
    return i;
  }

  void _setInvoice(Invoice n) {
    for (var k = 0; k < invoiceList.length; k++) {
      if (invoiceList[k].id == n.id) invoiceList[k] = n;
    }
  }

  @override
  Future<String> createInvoice(String appointmentId, List<DraftLine> lines) async {
    calls.add('createInvoice:$appointmentId');
    _fail();
    _requireClinic();
    await beforeAction?.call();
    final a = _own(appointmentId);
    if (!a.billable) throw businessError('invalid_transition');
    if (validateDraft(lines) != null) throw businessError('invalid_items');
    if (invoiceList.any((i) => invoiceAppt[i.id] == a.id && i.status != 'void')) throw businessError('invoice_exists');
    final id = 'inv-${invoiceList.length + 1}';
    final number = 'INV-20261211-${(invoiceList.length + 1).toString().padLeft(3, '0')}';
    invoiceAppt[id] = a.id;
    invoiceList.add(Invoice(
      id: id,
      number: number,
      status: 'unpaid',
      total: draftTotal(lines),
      createdAt: now,
      patientName: a.patientName,
      appointmentId: a.id,
      items: [for (final l in lines) InvoiceItem(name: l.name.trim(), price: l.price, qty: l.qty)],
    ));
    return id;
  }

  @override
  Future<void> payInvoice(String id, String method) async {
    calls.add('payInvoice:$id:$method');
    _fail();
    _requireClinic();
    await beforeAction?.call();
    final i = _invoice(id);
    if (!paymentMethodLabels.containsKey(method)) throw businessError('invalid_method');
    if (i.status != 'unpaid') throw businessError('invalid_transition');
    _setInvoice(Invoice(
      id: i.id, number: i.number, status: 'paid', method: method, total: i.total, paidAt: now,
      createdAt: i.createdAt, items: i.items, patientName: i.patientName, appointmentId: i.appointmentId,
    ));
  }

  @override
  Future<void> voidInvoice(String id, String reason) async {
    calls.add('voidInvoice:$id');
    _fail();
    _requireClinic();
    final i = _invoice(id);
    final r = reason.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (r.isEmpty) throw businessError('reason_required');
    if (r.length < 5) throw businessError('reason_too_short');
    if (r.length > 300) throw businessError('invalid_payload');
    if (i.status != 'unpaid' && i.status != 'paid') throw businessError('invalid_transition');
    _setInvoice(Invoice(
      id: i.id, number: i.number, status: 'void', method: i.method, total: i.total, voidReason: r, paidAt: i.paidAt,
      createdAt: i.createdAt, items: i.items, patientName: i.patientName, appointmentId: i.appointmentId,
    ));
  }

  /// Meniru clinic_report: klinik sendiri (juga yang dibekukan), rentang urut dan maksimal 366 hari.
  @override
  Future<List<ReportRow>> clinicReport(DateTime from, DateTime to) async {
    calls.add('report:${isoDate(from)}:${isoDate(to)}');
    _fail();
    final c = clinic;
    if (c == null || (c.status != ClinicStatus.approved && c.status != ClinicStatus.suspended)) {
      throw businessError('forbidden');
    }
    if (from.isAfter(to)) throw businessError('invalid_range');
    if (to.difference(from).inDays > 365) throw businessError('range_too_long');
    return [...reportRows];
  }
}
