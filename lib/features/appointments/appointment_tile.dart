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
    final muted = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => push(context, AppointmentDetailScreen(appointmentId: a.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.time, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    if (a.queueNumber != null) Text('No. ${a.queueNumber}', style: muted),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showPatient ? a.patientName : a.doctorName,
                      style: t.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty) Text(subtitle, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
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
