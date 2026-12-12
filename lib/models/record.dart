class PrescriptionLine {
  final String name;
  final String dose;
  final String instructions;
  const PrescriptionLine({required this.name, this.dose = '', this.instructions = ''});

  factory PrescriptionLine.fromJson(Map<String, dynamic> j) => PrescriptionLine(
    name: '${j['name'] ?? ''}',
    dose: '${j['dose'] ?? ''}',
    instructions: '${j['instructions'] ?? ''}',
  );
}

class Addendum {
  final String body;
  final DateTime createdAt;
  const Addendum({required this.body, required this.createdAt});
}

class MedicalRecord {
  final String id;
  final String appointmentId;
  final String patientName;
  final String doctorName;
  final String clinicName;
  final String? subjective;
  final String? objective;
  final String assessment;
  final String? plan;
  final List<PrescriptionLine> prescriptions;
  final String? patientNote;
  final DateTime createdAt;
  final List<Addendum> addenda;
  const MedicalRecord({
    required this.id,
    required this.appointmentId,
    required this.patientName,
    required this.doctorName,
    required this.clinicName,
    this.subjective,
    this.objective,
    required this.assessment,
    this.plan,
    this.prescriptions = const [],
    this.patientNote,
    required this.createdAt,
    this.addenda = const [],
  });

  factory MedicalRecord.fromRow(Map<String, dynamic> r, [List<Addendum> addenda = const []]) => MedicalRecord(
    id: r['id'] as String,
    appointmentId: r['appointment_id'] as String,
    patientName: r['patient_name'] as String,
    doctorName: r['doctor_name'] as String,
    clinicName: r['clinic_name'] as String,
    subjective: r['subjective'] as String?,
    objective: r['objective'] as String?,
    assessment: r['assessment'] as String,
    plan: r['plan'] as String?,
    prescriptions: [
      for (final p in (r['prescriptions'] as List? ?? const [])) PrescriptionLine.fromJson(p as Map<String, dynamic>),
    ],
    patientNote: r['patient_note'] as String?,
    createdAt: DateTime.parse(r['created_at'] as String).toUtc(),
    addenda: addenda,
  );
}
