import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../billing/invoice_detail_screen.dart';
import '../billing/invoice_form_screen.dart';
import '../patients/patient_detail_screen.dart';
import '../records/record_form_screen.dart';
import '../records/record_view.dart';

class AppointmentDetailScreen extends StatelessWidget {
  const AppointmentDetailScreen({super.key, required this.appointmentId});
  final String appointmentId;

  /// Label & ikon tombol untuk tiap status tujuan.
  static const _actions = {
    ApptStatus.confirmed: ('Konfirmasi', Icons.check_circle_outline),
    ApptStatus.checkedIn: ('Check-in (ambil antrean)', Icons.how_to_reg_outlined),
    ApptStatus.inProgress: ('Mulai periksa', Icons.medical_services_outlined),
    ApptStatus.noShow: ('Tidak hadir', Icons.person_off_outlined),
    ApptStatus.cancelled: ('Batalkan', Icons.cancel_outlined),
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final repo = s.repo!;
    final role = s.user!.role;
    final isPatient = role == Roles.patient;

    return Scaffold(
      appBar: AppBar(title: const Text('Detail Janji')),
      body: StreamView<Appointment?>(
        stream: () => repo.appointment(appointmentId),
        deps: [appointmentId],
        builder: (context, a) {
          if (a == null) return const EmptyView(icon: Icons.search_off, title: 'Janji tidak ditemukan');
          final t = Theme.of(context);

          // Aksi yang boleh dilakukan role ini dari status sekarang.
          final next = ApptStatus.nextOf(a.status).where((to) {
            if (to == ApptStatus.completed) return false; // hanya lewat form rekam medis
            if (isPatient) return to == ApptStatus.cancelled && ApptStatus.patientCanCancel(a.status);
            if (to == ApptStatus.inProgress) return Roles.canWriteRecords(role);
            return true;
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(a.patientName, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                          ),
                          StatusChip(a.status),
                        ],
                      ),
                      if (a.queueNumber != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: t.colorScheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            children: [
                              Text('Nomor Antrean', style: TextStyle(color: t.colorScheme.onPrimaryContainer)),
                              Text(
                                '${a.queueNumber}',
                                style: t.textTheme.displaySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: t.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Divider(height: 24),
                      InfoRow(icon: Icons.medical_services_outlined, label: 'Dokter', value: a.doctorName),
                      InfoRow(icon: Icons.event, label: 'Jadwal', value: '${longDate(parseDateKey(a.date))}, ${a.time}'),
                      InfoRow(icon: Icons.notes, label: 'Keluhan', value: a.complaint),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              for (final to in next)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ActionButton(
                    label: _actions[to]!.$1,
                    icon: _actions[to]!.$2,
                    danger: to == ApptStatus.cancelled || to == ApptStatus.noShow,
                    onPressed: () async {
                      if ((to == ApptStatus.cancelled || to == ApptStatus.noShow) &&
                          !await confirm(context, title: _actions[to]!.$1, message: 'Yakin? Slot jam akan dibuka kembali.', danger: true)) {
                        return;
                      }
                      if (context.mounted) await runAction(context, () => repo.setStatus(a, to), success: 'Status diperbarui');
                    },
                  ),
                ),
              if (a.status == ApptStatus.inProgress && Roles.canWriteRecords(role))
                FilledButton.icon(
                  onPressed: () => push(context, RecordFormScreen(appointment: a)),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Isi rekam medis & selesaikan'),
                ),
              if (!isPatient)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: TextButton.icon(
                    onPressed: () => push(context, PatientDetailScreen(patientId: a.patientId)),
                    icon: const Icon(Icons.person_outline),
                    label: const Text('Lihat data pasien'),
                  ),
                ),
              if (a.status == ApptStatus.completed && isPatient)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Card(
                    child: ListTile(leading: Icon(Icons.history), title: Text('Rekam medis & tagihan kunjungan ini ada di menu Riwayat.')),
                  ),
                ),
              // Rules: rekam medis hanya untuk tenaga medis, tagihan hanya untuk kasir.
              if (a.status == ApptStatus.completed && Roles.canWriteRecords(role)) ...[
                const SectionTitle('Rekam medis', inset: false),
                StreamView<MedicalRecord?>(
                  stream: () => repo.recordOfAppointment(a.id),
                  deps: [a.id],
                  builder: (context, r) => r == null ? const Text('Belum ada rekam medis.') : RecordView(r),
                ),
              ],
              if (a.status == ApptStatus.completed && Roles.canBill(role)) ...[
                const SectionTitle('Tagihan', inset: false),
                StreamView<Invoice?>(
                  stream: () => repo.invoiceOfAppointment(a.id),
                  deps: [a.id],
                  builder: (context, inv) {
                    if (inv != null) {
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.receipt_long),
                          title: Text(inv.number),
                          subtitle: Text(rupiah(inv.total)),
                          trailing: Pill(
                            label: inv.isPaid ? 'Lunas' : 'Belum bayar',
                            color: inv.isPaid ? const Color(0xFF047857) : const Color(0xFFB45309),
                          ),
                          onTap: () => push(context, InvoiceDetailScreen(invoiceId: inv.id)),
                        ),
                      );
                    }
                    return OutlinedButton.icon(
                      onPressed: () => push(context, InvoiceFormScreen(patientId: a.patientId, patientName: a.patientName, appointment: a)),
                      icon: const Icon(Icons.add),
                      label: const Text('Buat tagihan'),
                    );
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.icon, required this.onPressed, this.danger = false});
  final String label;
  final IconData icon;
  final bool danger;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    if (!danger) return LoadingButton(label: label, icon: icon, onPressed: onPressed);
    final c = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.error,
        side: BorderSide(color: c.error.withValues(alpha: 0.5)),
      ),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
    );
  }
}
