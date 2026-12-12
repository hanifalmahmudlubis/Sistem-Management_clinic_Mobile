import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/logic.dart';
import '../models/models.dart';
import 'auth_repository.dart';

/// Semua operasi data untuk satu klinik (tenant). Path: clinics/{clinicId}/...
class ClinicRepository {
  ClinicRepository(this.clinicId, {FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final String clinicId;
  final FirebaseFirestore _db;

  DocumentReference<Json> get _clinic => _db.collection('clinics').doc(clinicId);
  CollectionReference<Json> _col(String name) => _clinic.collection(name);

  List<T> _map<T>(QuerySnapshot<Json> s, T Function(DocumentSnapshot<Json>) f) => s.docs.map(f).toList();

  // ---------- Klinik ----------
  Stream<Clinic> clinicStream() => _clinic.snapshots().map(Clinic.fromDoc);

  Future<void> updateClinic(Clinic c) => _clinic.update(c.settingsMap());

  Future<String> regenerateCode(String oldCode) async {
    String? code;
    for (var i = 0; i < 5 && code == null; i++) {
      final c = generateClinicCode();
      if (!(await _db.collection('clinicCodes').doc(c).get()).exists) code = c;
    }
    if (code == null) throw const AppException('Gagal membuat kode baru. Coba lagi.');
    final batch = _db.batch()
      ..set(_db.collection('clinicCodes').doc(code), {'clinicId': clinicId})
      ..update(_clinic, {'code': code});
    if (oldCode.isNotEmpty) batch.delete(_db.collection('clinicCodes').doc(oldCode));
    await batch.commit();
    return code;
  }

  // ---------- Anggota ----------
  Stream<List<AppUser>> members() => _db
      .collection('users')
      .where('clinicId', isEqualTo: clinicId)
      .snapshots()
      .map((s) => _map(s, AppUser.fromDoc)..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  Future<void> setRole(String uid, String role) {
    if (!Roles.assignable.contains(role)) throw const AppException('Role tidak valid.');
    return _db.collection('users').doc(uid).update({'role': role});
  }

  // ---------- Pasien ----------
  // shortcut: memuat maks 500 pasien lalu filter di client; ganti ke pencarian server (Algolia/Typesense) bila > 500.
  Stream<List<Patient>> patients() => _col('patients').orderBy('nameLower').limit(500).snapshots().map((s) => _map(s, Patient.fromDoc));

  Stream<Patient?> patient(String id) => _col('patients').doc(id).snapshots().map((d) => d.exists ? Patient.fromDoc(d) : null);

  /// Tambah pasien walk-in (tanpa akun) dengan nomor RM otomatis.
  Future<Patient> addPatient(Patient p) async {
    final ref = _col('patients').doc();
    final mrn = await _db.runTransaction((tx) async {
      final counter = _col('counters').doc('mrn');
      final n = ((await tx.get(counter)).data()?['value'] as num? ?? 0).toInt() + 1;
      tx.set(counter, {'value': n});
      tx.set(ref, {...p.toMap(), 'mrn': formatMrn(n), 'createdAt': FieldValue.serverTimestamp()});
      return formatMrn(n);
    });
    return Patient(id: ref.id, mrn: mrn, name: p.name, phone: p.phone, gender: p.gender, address: p.address, birthDate: p.birthDate);
  }

  Future<void> updatePatient(Patient p) => _col('patients').doc(p.id).update(p.toMap());

  // ---------- Dokter ----------
  Stream<List<Doctor>> doctors({bool activeOnly = false}) =>
      _col('doctors').orderBy('name').snapshots().map((s) => _map(s, Doctor.fromDoc).where((d) => !activeOnly || d.active).toList());

  Future<void> saveDoctor(Doctor d) => d.id.isEmpty ? _col('doctors').add(d.toMap()) : _col('doctors').doc(d.id).set(d.toMap());

  Future<void> deleteDoctor(String id) => _col('doctors').doc(id).delete();

  // ---------- Layanan ----------
  Stream<List<ServiceItem>> services() => _col('services').orderBy('name').snapshots().map((s) => _map(s, ServiceItem.fromDoc));

  Future<void> saveService(ServiceItem s) => s.id.isEmpty ? _col('services').add(s.toMap()) : _col('services').doc(s.id).set(s.toMap());

  Future<void> deleteService(String id) => _col('services').doc(id).delete();

  // ---------- Janji temu ----------
  Stream<List<Appointment>> appointmentsOn(String date) =>
      _col('appointments').where('date', isEqualTo: date).snapshots().map((s) => _map(s, Appointment.fromDoc)..sort(_byQueueThenTime));

  Stream<List<Appointment>> appointmentsOfPatient(String patientId) => _col('appointments')
      .where('patientId', isEqualTo: patientId)
      .orderBy('date', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => _map(s, Appointment.fromDoc));

  Stream<List<Appointment>> pendingAppointments() => _col('appointments')
      .where('status', isEqualTo: ApptStatus.pending)
      .snapshots()
      .map((s) => _map(s, Appointment.fromDoc)..sort((a, b) => a.start.compareTo(b.start)));

  Stream<Appointment?> appointment(String id) =>
      _col('appointments').doc(id).snapshots().map((d) => d.exists ? Appointment.fromDoc(d) : null);

  /// Jam yang sudah terpakai untuk dokter & tanggal tertentu (dari dokumen kunci, tanpa data pasien).
  Stream<Set<String>> takenSlots(String doctorId, String date) => _col('slots')
      .where('doctorId', isEqualTo: doctorId)
      .where('date', isEqualTo: date)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()['time'] as String).toSet());

  static int _byQueueThenTime(Appointment a, Appointment b) {
    final qa = a.queueNumber, qb = b.queueNumber;
    if (qa != null && qb != null) return qa.compareTo(qb);
    if (qa != null) return -1;
    if (qb != null) return 1;
    return a.time.compareTo(b.time);
  }

  /// Booking atomik: gagal bila slot sudah dikunci janji lain.
  Future<void> book({
    required String patientId,
    required String patientName,
    required Doctor doctor,
    required String date,
    required String time,
    required String complaint,
    required String createdBy,
    String status = ApptStatus.pending,
  }) async {
    final apptRef = _col('appointments').doc();
    final slotRef = _col('slots').doc(slotKey(doctor.id, date, time));
    await _db.runTransaction((tx) async {
      if ((await tx.get(slotRef)).exists) {
        throw const AppException('Slot jam ini baru saja diambil. Silakan pilih jam lain.');
      }
      tx.set(slotRef, {'doctorId': doctor.id, 'date': date, 'time': time, 'appointmentId': apptRef.id});
      tx.set(apptRef, {
        'patientId': patientId,
        'patientName': patientName,
        'doctorId': doctor.id,
        'doctorName': doctor.name,
        'date': date,
        'time': time,
        'status': status,
        'complaint': complaint.trim(),
        'createdBy': createdBy,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Ubah status sesuai tabel transisi. Check-in memberi nomor antrean; batal/no-show melepas slot.
  Future<void> setStatus(Appointment a, String to) async {
    if (!ApptStatus.canTransition(a.status, to)) {
      throw AppException('Tidak bisa mengubah status dari ${ApptStatus.labels[a.status]} ke ${ApptStatus.labels[to]}.');
    }
    final ref = _col('appointments').doc(a.id);
    final update = {'status': to, 'updatedAt': FieldValue.serverTimestamp()};
    if (to == ApptStatus.checkedIn) {
      await _db.runTransaction((tx) async {
        final counter = _col('counters').doc('queue_${a.date}');
        final n = ((await tx.get(counter)).data()?['value'] as num? ?? 0).toInt() + 1;
        tx.set(counter, {'value': n});
        tx.update(ref, {...update, 'queueNumber': n});
      });
      return;
    }
    final batch = _db.batch()..update(ref, update);
    if (!ApptStatus.holdsSlot(to)) batch.delete(_col('slots').doc(slotKey(a.doctorId, a.date, a.time)));
    await batch.commit();
  }

  // ---------- Rekam medis ----------
  Stream<List<MedicalRecord>> recordsOfPatient(String patientId) => _col(
    'records',
  ).where('patientId', isEqualTo: patientId).orderBy('date', descending: true).snapshots().map((s) => _map(s, MedicalRecord.fromDoc));

  Stream<MedicalRecord?> recordOfAppointment(String appointmentId) => _col('records')
      .where('appointmentId', isEqualTo: appointmentId)
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isEmpty ? null : MedicalRecord.fromDoc(s.docs.first));

  /// Simpan rekam medis dan selesaikan janji temu dalam satu batch.
  Future<void> saveRecordAndComplete(MedicalRecord r, Appointment a) async {
    if (!ApptStatus.canTransition(a.status, ApptStatus.completed)) {
      throw const AppException('Rekam medis hanya bisa disimpan saat pasien sedang diperiksa.');
    }
    final batch = _db.batch()
      ..set(_col('records').doc(), {...r.toMap(), 'createdAt': FieldValue.serverTimestamp()})
      ..update(_col('appointments').doc(a.id), {'status': ApptStatus.completed, 'updatedAt': FieldValue.serverTimestamp()});
    await batch.commit();
  }

  // ---------- Tagihan ----------
  Stream<List<Invoice>> invoices({String? status}) {
    Query<Json> q = _col('invoices');
    if (status != null) q = q.where('status', isEqualTo: status);
    return q.orderBy('createdAt', descending: true).limit(200).snapshots().map((s) => _map(s, Invoice.fromDoc));
  }

  Stream<List<Invoice>> invoicesOfPatient(String patientId) => _col(
    'invoices',
  ).where('patientId', isEqualTo: patientId).orderBy('createdAt', descending: true).snapshots().map((s) => _map(s, Invoice.fromDoc));

  Stream<Invoice?> invoiceOfAppointment(String appointmentId) => _col(
    'invoices',
  ).where('appointmentId', isEqualTo: appointmentId).limit(1).snapshots().map((s) => s.docs.isEmpty ? null : Invoice.fromDoc(s.docs.first));

  Stream<Invoice?> invoice(String id) => _col('invoices').doc(id).snapshots().map((d) => d.exists ? Invoice.fromDoc(d) : null);

  /// Total pembayaran lunas sejak [from] (dipakai dashboard: pendapatan hari ini).
  Stream<int> revenueSince(DateTime from) => _col('invoices')
      .where('paidAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
      .snapshots()
      .map((s) => s.docs.fold<int>(0, (acc, d) => acc + ((d.data()['total'] as num?)?.toInt() ?? 0)));

  Future<String> createInvoice({
    required String patientId,
    required String patientName,
    required List<InvoiceItem> items,
    String? appointmentId,
  }) async {
    final err = validateInvoiceItems(items);
    if (err != null) throw AppException(err);
    final ref = _col('invoices').doc();
    final now = DateTime.now();
    await _db.runTransaction((tx) async {
      final counter = _col('counters').doc('inv_${dateKey(now)}');
      final n = ((await tx.get(counter)).data()?['value'] as num? ?? 0).toInt() + 1;
      tx.set(counter, {'value': n});
      tx.set(ref, {
        'number': formatInvoiceNumber(now, n),
        'patientId': patientId,
        'patientName': patientName,
        'appointmentId': appointmentId,
        'items': items.map((i) => i.toMap()).toList(),
        'total': invoiceTotal(items),
        'status': Invoice.unpaid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    return ref.id;
  }

  Future<void> payInvoice(String id, String method) {
    if (!paymentMethods.containsKey(method)) throw const AppException('Metode pembayaran tidak valid.');
    return _col('invoices').doc(id).update({'status': Invoice.paid, 'method': method, 'paidAt': FieldValue.serverTimestamp()});
  }
}
