import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import 'patient_detail_screen.dart';
import 'patient_form_screen.dart';

bool matchesPatient(Patient p, String q) {
  final query = q.trim().toLowerCase();
  if (query.isEmpty) return true;
  return p.name.toLowerCase().contains(query) || p.mrn.toLowerCase().contains(query) || p.phone.contains(query);
}

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key});

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<Session>().repo!;
    return Scaffold(
      appBar: AppBar(title: const Text('Pasien')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
        onPressed: () => push(context, const PatientFormScreen()),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Pasien baru'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SearchBar(
              hintText: 'Cari nama, no. RM, atau telepon',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: StreamView<List<Patient>>(
              stream: repo.patients,
              deps: [repo.clinicId],
              builder: (context, all) {
                final list = all.where((p) => matchesPatient(p, _q)).toList();
                if (list.isEmpty) {
                  return EmptyView(icon: Icons.people_outline, title: all.isEmpty ? 'Belum ada pasien' : 'Pasien tidak ditemukan');
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => PatientCard(list[i], onTap: () => push(context, PatientDetailScreen(patientId: list[i].id))),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PatientCard extends StatelessWidget {
  const PatientCard(this.p, {super.key, required this.onTap});
  final Patient p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      onTap: onTap,
      leading: InitialsAvatar(p.name),
      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${p.mrn} · ${p.phone.isEmpty ? '-' : p.phone}'),
      trailing: p.userId != null
          ? const Tooltip(message: 'Punya akun aplikasi', child: Icon(Icons.verified_user_outlined, size: 20))
          : null,
    ),
  );
}
