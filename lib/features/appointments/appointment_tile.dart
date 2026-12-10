import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import 'appointment_detail_screen.dart';

class AppointmentTile extends StatelessWidget {
  const AppointmentTile(this.a, {super.key, this.showDoctor = false, this.showDate = false, this.showPatient = true});
  final Appointment a;
  final bool showDoctor, showDate, showPatient;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final subtitle = [
      if (showDate) shortDate(parseDateKey(a.date)),
      if (showDoctor && showPatient) a.doctorName,
      if (a.complaint.isNotEmpty) a.complaint,
    ].join(' · ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => push(context, AppointmentDetailScreen(appointmentId: a.id)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 58,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: t.colorScheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  children: [
                    Text(
                      a.queueNumber != null ? 'No.' : 'Jam',
                      style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.onPrimaryContainer),
                    ),
                    Text(
                      a.queueNumber?.toString() ?? a.time,
                      style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: t.colorScheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showPatient ? a.patientName : a.doctorName,
                      style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      a.queueNumber != null ? '${a.time} · $subtitle' : subtitle,
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(a.status),
            ],
          ),
        ),
      ),
    );
  }
}
