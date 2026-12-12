import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../appointments/appointment_tile.dart';
import '../appointments/booking_screen.dart';
import '../billing/invoice_tile.dart';
import '../records/record_view.dart';
import 'patient_form_screen.dart';

class PatientDetailScreen extends StatelessWidget {
  const PatientDetailScreen({super.key, required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final repo = s.repo!;
    final role = s.user!.role;
    return StreamView<Patient?>(
      stream: () => repo.patient(patientId),
      deps: [patientId],
      builder: (context, p) {
        if (p == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyView(icon: Icons.search_off, title: 'Pasien tidak ditemukan'),
          );
        }
        final age = ageOn(p.birthDate, DateTime.now());
        return DefaultTabController(
          length: 1 + (Roles.canWriteRecords(role) ? 1 : 0) + (Roles.canBill(role) ? 1 : 0),
          child: Scaffold(
            appBar: AppBar(
              title: Text(p.name),
              actions: [
                IconButton(
                  tooltip: 'Ubah data',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => push(context, PatientFormScreen(patient: p)),
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
              onPressed: () => push(context, BookingScreen(patient: p)),
              icon: const Icon(Icons.event_available),
              label: const Text('Buat janji'),
            ),
            body: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                InitialsAvatar(p.name, radius: 28),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.mrn, style: Theme.of(context).textTheme.labelLarge),
                                      Text(
                                        [genders[p.gender] ?? '', if (age != null) '$age tahun'].where((e) => e.isNotEmpty).join(' · '),
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            InfoRow(icon: Icons.phone_outlined, label: 'Telepon', value: p.phone),
                            InfoRow(
                              icon: Icons.cake_outlined,
                              label: 'Tanggal lahir',
                              value: p.birthDate == null ? '' : shortDate(p.birthDate!),
                            ),
                            InfoRow(icon: Icons.home_outlined, label: 'Alamat', value: p.address),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: TabBar(
                    tabs: [
                      const Tab(text: 'Kunjungan'),
                      if (Roles.canWriteRecords(role)) const Tab(text: 'Rekam medis'),
                      if (Roles.canBill(role)) const Tab(text: 'Tagihan'),
                    ],
                  ),
                ),
              ],
              body: TabBarView(
                children: [
                  StreamView<List<Appointment>>(
                    stream: () => repo.appointmentsOfPatient(p.id),
                    deps: [p.id],
                    builder: (context, list) => list.isEmpty
                        ? const EmptyView(icon: Icons.event_note_outlined, title: 'Belum ada kunjungan')
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                            children: [
                              for (final a in list)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: AppointmentTile(a, showDate: true, showPatient: false),
                                ),
                            ],
                          ),
                  ),
                  if (Roles.canWriteRecords(role))
                    StreamView<List<MedicalRecord>>(
                      stream: () => repo.recordsOfPatient(p.id),
                      deps: [p.id],
                      builder: (context, list) => list.isEmpty
                          ? const EmptyView(icon: Icons.folder_open_outlined, title: 'Belum ada rekam medis')
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                              children: [for (final r in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: RecordView(r))],
                            ),
                    ),
                  if (Roles.canBill(role))
                    StreamView<List<Invoice>>(
                      stream: () => repo.invoicesOfPatient(p.id),
                      deps: [p.id],
                      builder: (context, list) => list.isEmpty
                          ? const EmptyView(icon: Icons.receipt_long_outlined, title: 'Belum ada tagihan')
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                              children: [for (final i in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: InvoiceTile(i))],
                            ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
