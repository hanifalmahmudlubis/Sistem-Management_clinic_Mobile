import 'clinic.dart' show TimeRange;

String _hhmm(Object? v) {
  final s = '$v';
  return s.length >= 5 ? s.substring(0, 5) : s;
}

class DoctorSession {
  final int weekday; // 1 = Senin
  final TimeRange range;
  const DoctorSession({required this.weekday, required this.range});

  factory DoctorSession.fromRow(Map<String, dynamic> r) => DoctorSession(
    weekday: (r['weekday'] as num).toInt(),
    range: TimeRange(_hhmm(r['start_time']), _hhmm(r['end_time'])),
  );
}

class Doctor {
  final String id;
  final String name;
  final String specialty;
  final int fee; // rupiah
  final String? bio;
  final List<DoctorSession> sessions;
  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    this.fee = 0,
    this.bio,
    this.sessions = const [],
  });

  factory Doctor.fromRow(Map<String, dynamic> r) {
    final spec = r['specialties'];
    final sessions =
        [
          for (final s in (r['doctor_sessions'] as List? ?? const []))
            DoctorSession.fromRow(s as Map<String, dynamic>),
        ]..sort((a, b) {
          final byDay = a.weekday.compareTo(b.weekday);
          return byDay != 0 ? byDay : a.range.start.compareTo(b.range.start);
        });
    return Doctor(
      id: r['id'] as String,
      name: r['name'] as String,
      specialty: spec is Map ? '${spec['name']}' : '',
      fee: (r['fee'] as num?)?.toInt() ?? 0,
      bio: r['bio'] as String?,
      sessions: sessions,
    );
  }
}
