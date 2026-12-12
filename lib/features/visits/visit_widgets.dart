import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ticket.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../models/appointment.dart';

({String label, IconData icon, StatusTone tone}) statusInfo(String status) => switch (status) {
  'confirmed' => (label: 'Terjadwal', icon: Icons.event_available_outlined, tone: StatusTone.info),
  'checked_in' => (label: 'Sudah check-in', icon: Icons.how_to_reg_outlined, tone: StatusTone.good),
  'in_progress' => (label: 'Sedang diperiksa', icon: Icons.medical_services_outlined, tone: StatusTone.good),
  'completed' => (label: 'Selesai', icon: Icons.check_circle_outline, tone: StatusTone.good),
  'cancelled' => (label: 'Dibatalkan', icon: Icons.cancel_outlined, tone: StatusTone.danger),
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

/// Tiket janji: nomor antrean bila sudah check-in, kalau belum jam janji sebagai pahlawan.
QueueTicket appointmentTicket(Appointment a, {VoidCallback? onTap}) {
  final inQueue = (a.status == 'checked_in' || a.status == 'in_progress') && a.queueNo != null;
  return QueueTicket(
    heroCaption: inQueue ? 'Nomor antrean Anda' : 'Jam janji (WIB)',
    hero: inQueue ? '${a.queueNo}' : formatWibTime(a.startsAt),
    doctor: a.doctorName,
    clinic: a.clinicName,
    // Bila jam sudah jadi pahlawan tiket, baris tanggal tidak mengulang jam.
    when: inQueue ? appointmentWhen(a) : formatWibDateLong(a.startsAt),
    bookingCode: a.isOpen ? a.bookingCode : null,
    onTap: onTap,
  );
}

class AppointmentCard extends StatelessWidget {
  final Appointment a;
  final VoidCallback onTap;
  const AppointmentCard({super.key, required this.a, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsTile(a.clinicName),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.clinicName, style: t.textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: Gap.xs),
                IconText(Icons.person_outline, a.doctorName),
                const SizedBox(height: Gap.xs),
                IconText(Icons.event_outlined, appointmentWhen(a)),
                const SizedBox(height: Gap.md),
                AppointmentStatus(a.status),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: t.colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }
}
