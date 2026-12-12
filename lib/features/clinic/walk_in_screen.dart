import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ops_logic.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import '../../models/partner.dart';
import '../auth/auth_widgets.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';

/// Pasien datang langsung: masuk antrean hari ini. Kode pasien (opsional) menautkan kunjungan ke akun pasien.
class WalkInScreen extends StatefulWidget {
  const WalkInScreen({super.key});

  @override
  State<WalkInScreen> createState() => _WalkInScreenState();
}

class _WalkInScreenState extends State<WalkInScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _doctorId;
  String? _done;

  @override
  void dispose() {
    for (final c in [_name, _phone, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(OwnClinic clinic) async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<ClinicRepository>();
    final code = normalizeCode(_code.text);
    setState(() => _done = null);
    await submit(() async {
      await repo.addWalkIn(
        doctorId: _doctorId!,
        name: tidy(_name.text),
        phone: normalizePhone(_phone.text),
        patientCode: code.isEmpty ? null : code,
      );
      if (!mounted) return;
      final linked = code.isEmpty ? '' : ' Kunjungan tertaut ke akun pasien.';
      setState(() => _done = '${tidy(_name.text)} masuk antrean.$linked');
      _name.clear();
      _phone.clear();
      _code.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Pasien langsung',
      body: ClinicData<List<StaffDoctor>>(
        load: (repo, clinic) async => [
          for (final d in await repo.doctors(clinic.id))
            if (d.status == DoctorStatus.approved) d,
        ],
        isEmpty: (l) => l.isEmpty,
        emptyTitle: 'Belum ada dokter aktif',
        emptyMessage: 'Pasien langsung hanya bisa dimasukkan ke dokter yang sudah diperiksa admin.',
        builder: (context, doctors, clinic, reload) => PartnerList(
          children: [
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('name'),
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Nama pasien'),
                    validator: V.name,
                  ),
                  gapField,
                  TextFormField(
                    key: const Key('phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Nomor telepon'),
                    validator: V.phone,
                  ),
                  gapField,
                  DropdownButtonFormField<String>(
                    key: const Key('doctor'),
                    initialValue: doctors.any((d) => d.id == _doctorId) ? _doctorId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Dokter'),
                    items: [for (final d in doctors) DropdownMenuItem(value: d.id, child: Text(d.name, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => _doctorId = v,
                    validator: (v) => v == null ? 'Pilih dokter' : null,
                  ),
                  gapField,
                  TextFormField(
                    key: const Key('patient_code'),
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Kode pasien (opsional)',
                      helperText: 'Dari aplikasi pasien, berlaku 10 menit. Menautkan kunjungan ke akunnya.',
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  ErrorText(error),
                  if (_done != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.md),
                      child: Text(_done!, key: const Key('done')),
                    ),
                  PrimaryButton(key: const Key('submit'), label: 'Masukkan ke antrean', busy: busy, onPressed: () => _save(clinic)),
                  const SizedBox(height: Gap.sm),
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => context.pop(),
                    child: const Text('Kembali ke hari ini'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
