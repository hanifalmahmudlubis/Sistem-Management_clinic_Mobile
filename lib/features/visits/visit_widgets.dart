import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../models/appointment.dart';

({String label, IconData icon, StatusTone tone}) statusInfo(String status) => switch (status) {
  'confirmed' => (label: 'Terjadwal', icon: Icons.event_available_outlined, tone: StatusTone.neutral),
  'checked_in' => (label: 'Sudah check-in', icon: Icons.how_to_reg_outlined, tone: StatusTone.good),
  'in_progress' => (label: 'Sedang diperiksa', icon: Icons.medical_services_outlined, tone: StatusTone.good),
  'completed' => (label: 'Selesai', icon: Icons.check_circle_outline, tone: StatusTone.good),
  'cancelled' => (label: 'Dibatalkan', icon: Icons.cancel_outlined, tone: StatusTone.warn),
  'no_show' => (label: 'Tidak hadir', icon: Icons.person_off_outlined, tone: StatusTone.warn),
  _ => (label: status, icon: Icons.info_outline, tone: StatusTone.neutral),
};

class AppointmentStatus extends StatelessWidget {
  final String status;
  const AppointmentStatus(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final i = statusInfo(status);
    return StatusLabel(label: i.label, icon: i.icon, tone: i.tone);
  }
}

String appointmentWhen(Appointment a) => '${formatWibDateLong(a.startsAt)}, ${formatWibTime(a.startsAt)} WIB';

class AppointmentCard extends StatelessWidget {
  final Appointment a;
  final VoidCallback onTap;
  const AppointmentCard({super.key, required this.a, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a.clinicName, style: t.textTheme.titleMedium),
              Text(a.doctorName, style: t.textTheme.bodyMedium),
              const SizedBox(height: Gap.xs),
              Text(appointmentWhen(a), style: t.textTheme.bodyMedium),
              const SizedBox(height: Gap.sm),
              AppointmentStatus(a.status),
            ],
          ),
        ),
      ),
    );
  }
}
