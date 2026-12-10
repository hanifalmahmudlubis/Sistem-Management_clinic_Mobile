import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/logic.dart';

typedef Json = Map<String, dynamic>;

DateTime? _ts(Object? v) => v is Timestamp ? v.toDate() : null;
Timestamp? _toTs(DateTime? d) => d == null ? null : Timestamp.fromDate(d);
String _s(Json m, String k) => m[k] as String? ?? '';
int _i(Json m, String k, [int def = 0]) => (m[k] as num?)?.toInt() ?? def;

class AppUser {
  final String uid, name, email, phone, address, gender, role;
  final String? clinicId;
  final DateTime? birthDate;

  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    this.phone = '',
    this.address = '',
    this.gender = '',
    required this.role,
    this.clinicId,
    this.birthDate,
  });

  bool get isStaff => Roles.isStaff(role);
  bool get isManager => Roles.isManager(role);

  factory AppUser.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return AppUser(
      uid: d.id,
      name: _s(m, 'name'),
      email: _s(m, 'email'),
      phone: _s(m, 'phone'),
      address: _s(m, 'address'),
      gender: _s(m, 'gender'),
      role: m['role'] as String? ?? Roles.patient,
      clinicId: m['clinicId'] as String?,
      birthDate: _ts(m['birthDate']),
    );
  }

  /// Field profil yang boleh diubah pemilik akun sendiri.
  Json profileMap() => {'name': name, 'phone': phone, 'address': address, 'gender': gender, 'birthDate': _toTs(birthDate)};
}

class Clinic {
  final String id, name, address, phone, email, description, openingHours, code, ownerId;
  final int slotMinutes, colorValue;

  static const defaultColor = 0xFF0E7490;

  const Clinic({
    required this.id,
    required this.name,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.description = '',
    this.openingHours = '',
    required this.code,
    required this.ownerId,
    this.slotMinutes = 30,
    this.colorValue = defaultColor,
  });

  factory Clinic.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return Clinic(
      id: d.id,
      name: _s(m, 'name'),
      address: _s(m, 'address'),
      phone: _s(m, 'phone'),
      email: _s(m, 'email'),
      description: _s(m, 'description'),
      openingHours: _s(m, 'openingHours'),
      code: _s(m, 'code'),
      ownerId: _s(m, 'ownerId'),
      slotMinutes: _i(m, 'slotMinutes', 30),
      colorValue: _i(m, 'colorValue', defaultColor),
    );
  }

  /// Field yang bisa diubah dari layar pengaturan.
  Json settingsMap() => {
    'name': name,
    'address': address,
    'phone': phone,
    'email': email,
    'description': description,
    'openingHours': openingHours,
    'slotMinutes': slotMinutes,
    'colorValue': colorValue,
  };
}

class Patient {
  final String id, mrn, name, phone, gender, address;
  final String? userId;
  final DateTime? birthDate;

  const Patient({
    required this.id,
    required this.mrn,
    required this.name,
    this.phone = '',
    this.gender = '',
    this.address = '',
    this.userId,
    this.birthDate,
  });

  factory Patient.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return Patient(
      id: d.id,
      mrn: _s(m, 'mrn'),
      name: _s(m, 'name'),
      phone: _s(m, 'phone'),
      gender: _s(m, 'gender'),
      address: _s(m, 'address'),
      userId: m['userId'] as String?,
      birthDate: _ts(m['birthDate']),
    );
  }

  Json toMap() => {
    'name': name,
    'nameLower': name.toLowerCase(),
    'phone': phone,
    'gender': gender,
    'address': address,
    'birthDate': _toTs(birthDate),
  };
}

class Doctor {
  final String id, name, specialization, phone, email, bio;
  final int fee;
  final bool active;
  final Map<String, DaySchedule> schedule; // kunci '1'..'7'

  const Doctor({
    required this.id,
    required this.name,
    required this.specialization,
    this.phone = '',
    this.email = '',
    this.bio = '',
    this.fee = 0,
    this.active = true,
    this.schedule = const {},
  });

  DaySchedule? scheduleOn(DateTime d) => schedule[weekdayKey(d)];

  String get scheduleSummary => summarizeSchedule(schedule);

  factory Doctor.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    final raw = m['schedule'];
    final sched = <String, DaySchedule>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        final s = DaySchedule.fromMap(v);
        if (s != null) sched[k.toString()] = s;
      });
    }
    return Doctor(
      id: d.id,
      name: _s(m, 'name'),
      specialization: _s(m, 'specialization'),
      phone: _s(m, 'phone'),
      email: _s(m, 'email'),
      bio: _s(m, 'bio'),
      fee: _i(m, 'fee'),
      active: m['active'] as bool? ?? true,
      schedule: sched,
    );
  }

  Json toMap() => {
    'name': name,
    'specialization': specialization,
    'phone': phone,
    'email': email,
    'bio': bio,
    'fee': fee,
    'active': active,
    'schedule': schedule.map((k, v) => MapEntry(k, v.toMap())),
  };
}

class ServiceItem {
  final String id, name;
  final int price;
  final bool active;

  const ServiceItem({required this.id, required this.name, required this.price, this.active = true});

  factory ServiceItem.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return ServiceItem(id: d.id, name: _s(m, 'name'), price: _i(m, 'price'), active: m['active'] as bool? ?? true);
  }

  Json toMap() => {'name': name, 'price': price, 'active': active};
}

class Appointment {
  final String id, patientId, patientName, doctorId, doctorName, date, time, status, complaint, createdBy;
  final int? queueNumber;

  const Appointment({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.doctorId,
    required this.doctorName,
    required this.date,
    required this.time,
    required this.status,
    this.complaint = '',
    this.createdBy = '',
    this.queueNumber,
  });

  DateTime get start => DateTime.parse('${date}T$time:00');

  factory Appointment.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return Appointment(
      id: d.id,
      patientId: _s(m, 'patientId'),
      patientName: _s(m, 'patientName'),
      doctorId: _s(m, 'doctorId'),
      doctorName: _s(m, 'doctorName'),
      date: _s(m, 'date'),
      time: _s(m, 'time'),
      status: m['status'] as String? ?? ApptStatus.pending,
      complaint: _s(m, 'complaint'),
      createdBy: _s(m, 'createdBy'),
      queueNumber: (m['queueNumber'] as num?)?.toInt(),
    );
  }
}

class MedicalRecord {
  final String id, appointmentId, patientId, patientName, doctorId, doctorName;
  final String subjective, objective, assessment, plan, notes;
  final List<String> prescriptions;
  final DateTime date;

  const MedicalRecord({
    required this.id,
    required this.appointmentId,
    required this.patientId,
    required this.patientName,
    required this.doctorId,
    required this.doctorName,
    this.subjective = '',
    this.objective = '',
    required this.assessment,
    this.plan = '',
    this.notes = '',
    this.prescriptions = const [],
    required this.date,
  });

  factory MedicalRecord.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return MedicalRecord(
      id: d.id,
      appointmentId: _s(m, 'appointmentId'),
      patientId: _s(m, 'patientId'),
      patientName: _s(m, 'patientName'),
      doctorId: _s(m, 'doctorId'),
      doctorName: _s(m, 'doctorName'),
      subjective: _s(m, 'subjective'),
      objective: _s(m, 'objective'),
      assessment: _s(m, 'assessment'),
      plan: _s(m, 'plan'),
      notes: _s(m, 'notes'),
      prescriptions: List<String>.from(m['prescriptions'] as List? ?? const []),
      date: _ts(m['date']) ?? DateTime.now(),
    );
  }

  Json toMap() => {
    'appointmentId': appointmentId,
    'patientId': patientId,
    'patientName': patientName,
    'doctorId': doctorId,
    'doctorName': doctorName,
    'subjective': subjective,
    'objective': objective,
    'assessment': assessment,
    'plan': plan,
    'notes': notes,
    'prescriptions': prescriptions,
    'date': Timestamp.fromDate(date),
  };
}

class Invoice {
  final String id, number, patientId, patientName, status;
  final String? appointmentId, method;
  final List<InvoiceItem> items;
  final int total;
  final DateTime? createdAt, paidAt;

  static const unpaid = 'unpaid';
  static const paid = 'paid';

  const Invoice({
    required this.id,
    required this.number,
    required this.patientId,
    required this.patientName,
    required this.status,
    required this.items,
    required this.total,
    this.appointmentId,
    this.method,
    this.createdAt,
    this.paidAt,
  });

  bool get isPaid => status == paid;

  factory Invoice.fromDoc(DocumentSnapshot<Json> d) {
    final m = d.data() ?? {};
    return Invoice(
      id: d.id,
      number: _s(m, 'number'),
      patientId: _s(m, 'patientId'),
      patientName: _s(m, 'patientName'),
      status: m['status'] as String? ?? unpaid,
      appointmentId: m['appointmentId'] as String?,
      method: m['method'] as String?,
      items: [for (final i in (m['items'] as List? ?? const [])) InvoiceItem.fromMap(Map<String, dynamic>.from(i as Map))],
      total: _i(m, 'total'),
      createdAt: _ts(m['createdAt']),
      paidAt: _ts(m['paidAt']),
    );
  }
}
