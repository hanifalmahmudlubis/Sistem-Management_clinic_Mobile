import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import 'doctor_form_screen.dart';

class DoctorsScreen extends StatelessWidget {
  const DoctorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final canEdit = s.user!.isManager;
    return Scaffold(
      appBar: AppBar(title: const Text('Dokter & Jadwal')),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
              onPressed: () => push(context, const DoctorFormScreen()),
              icon: const Icon(Icons.add),
              label: const Text('Dokter'),
            )
          : null,
      body: StreamView<List<Doctor>>(
        stream: s.repo!.doctors,
        deps: [s.repo!.clinicId],
        builder: (context, list) => list.isEmpty
            ? const EmptyView(
                icon: Icons.medical_services_outlined,
                title: 'Belum ada dokter',
                message: 'Tambahkan dokter beserta jadwal praktiknya.',
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final d = list[i];
                  return Card(
                    child: ListTile(
                      onTap: canEdit ? () => push(context, DoctorFormScreen(doctor: d)) : null,
                      leading: InitialsAvatar(d.name),
                      title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${d.specialization} · ${rupiah(d.fee)}\n${d.scheduleSummary}'),
                      isThreeLine: true,
                      trailing: d.active ? null : const Pill(label: 'Nonaktif', color: Color(0xFF475569)),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
