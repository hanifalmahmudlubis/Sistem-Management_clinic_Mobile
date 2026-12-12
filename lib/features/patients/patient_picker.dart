import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import 'patient_form_screen.dart';
import 'patients_screen.dart';

/// Bottom sheet untuk memilih pasien (atau membuat pasien baru). Mengembalikan pasien terpilih.
Future<Patient?> pickPatient(BuildContext context) =>
    showModalBottomSheet<Patient>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _PatientPicker());

class _PatientPicker extends StatefulWidget {
  const _PatientPicker();

  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Session>().repo!;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Cari pasien', prefixIcon: Icon(Icons.search)),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Pasien baru',
                  icon: const Icon(Icons.person_add_alt),
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    final p = await nav.push<Patient>(MaterialPageRoute(builder: (_) => const PatientFormScreen()));
                    if (p != null) nav.pop(p);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<Patient>>(
              stream: repo.patients,
              builder: (context, all) {
                final list = all.where((p) => matchesPatient(p, _q)).toList();
                if (list.isEmpty) {
                  return const EmptyView(
                    icon: Icons.person_search,
                    title: 'Tidak ditemukan',
                    message: 'Tambah pasien baru dengan tombol +',
                  );
                }
                return ListView.separated(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => PatientCard(list[i], onTap: () => Navigator.pop(context, list[i])),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
