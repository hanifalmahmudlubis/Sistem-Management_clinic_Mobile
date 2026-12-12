import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../data/catalog_repository.dart';
import '../../data/clinic_repository.dart';
import '../../models/clinic.dart' show Specialty;
import '../../models/partner.dart';
import '../auth/auth_widgets.dart';
import 'partner_widgets.dart';

typedef _FormData = ({List<Specialty> specialties, StaffDoctor? doctor});

/// Tambah atau ubah dokter. Mengubah nama, spesialisasi, atau SIP dokter yang sudah diperiksa membuatnya diperiksa ulang admin.
class DoctorFormScreen extends StatefulWidget {
  final String? doctorId;
  const DoctorFormScreen({super.key, this.doctorId});

  @override
  State<DoctorFormScreen> createState() => _DoctorFormScreenState();
}

class _DoctorFormScreenState extends State<DoctorFormScreen> with SubmitMixin {
  late Future<_FormData> _future;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _fee = TextEditingController(text: '0');
  final _slot = TextEditingController(text: '30');
  final _bio = TextEditingController();
  final _email = TextEditingController();
  final _sip = TextEditingController();
  final _sipExp = TextEditingController();
  int? _specialtyId;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _fee, _slot, _bio, _email, _sip, _sipExp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<_FormData> _load() async {
    final catalog = context.read<CatalogRepository>();
    final repo = context.read<ClinicRepository>();
    final specialties = await catalog.specialties();
    StaffDoctor? doctor;
    if (widget.doctorId != null) {
      final c = await repo.myClinic();
      if (c == null) throw businessError('forbidden');
      final list = await repo.doctors(c.id);
      doctor = list.where((d) => d.id == widget.doctorId).firstOrNull;
      if (doctor == null) throw businessError('not_found');
      _name.text = doctor.name;
      _fee.text = '${doctor.fee}';
      _slot.text = '${doctor.slotMinutes}';
      _bio.text = doctor.bio ?? '';
      _email.text = doctor.email ?? '';
      _sip.text = doctor.sip ?? '';
      _sipExp.text = dbToField(doctor.sipExpiresOn);
      _specialtyId = doctor.specialtyId;
    }
    return (specialties: specialties, doctor: doctor);
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  Map<String, Object?> _values() => {
    'name': tidy(_name.text),
    'specialty_id': _specialtyId,
    'fee': parseMoney(_fee.text),
    'slot_minutes': int.tryParse(_slot.text.trim()),
    'bio': _bio.text.trim().isEmpty ? null : _bio.text.trim(),
    'email': _email.text.trim().toLowerCase(),
    'sip': tidy(_sip.text),
    'sip_expires_on': fieldToDb(_sipExp.text),
  };

  Future<void> _save(StaffDoctor? doctor) async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<ClinicRepository>();
    final values = _values();
    if (doctor != null && doctor.status == DoctorStatus.approved && await _needsRecheckConfirm(repo, doctor, values)) {
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Dokter perlu diverifikasi ulang'),
          content: const Text(
            'Mengubah nama, spesialisasi, atau SIP membuat dokter ini diperiksa ulang admin. Selama menunggu, dokter tidak tampil untuk '
            'pasien baru dan tidak dapat memanggil antrean sampai diverifikasi ulang. Lanjutkan menyimpan?',
          ),
          actions: [
            TextButton(
              key: const Key('recheck_cancel'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Batal'),
            ),
            TextButton(
              key: const Key('recheck_confirm'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Simpan perubahan'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await submit(() async {
      if (doctor == null) {
        await repo.addDoctor(values);
      } else {
        final current = <String, Object?>{
          'name': doctor.name,
          'specialty_id': doctor.specialtyId,
          'fee': doctor.fee,
          'slot_minutes': doctor.slotMinutes,
          'bio': doctor.bio,
          'email': doctor.email,
          'sip': doctor.sip,
          'sip_expires_on': doctor.sipExpiresOn == null ? null : dbDate(doctor.sipExpiresOn!),
        };
        final diff = {
          for (final e in values.entries)
            if (e.value != current[e.key]) e.key: e.value,
        };
        if (diff.isNotEmpty) await repo.updateDoctor(doctor.id, diff);
      }
      if (mounted) context.pop();
    });
  }

  /// Nama, spesialisasi, SIP, atau masa berlaku SIP berubah pada dokter approved yang masih punya janji mendatang
  /// (aturan `update_doctor`: semuanya memicu pemeriksaan ulang).
  Future<bool> _needsRecheckConfirm(ClinicRepository repo, StaffDoctor doctor, Map<String, Object?> values) async {
    final nameChanged = values['name'] != doctor.name;
    final sipChanged = tidy('${values['sip'] ?? ''}').toLowerCase() != tidy(doctor.sip ?? '').toLowerCase() ||
        values['sip_expires_on'] != (doctor.sipExpiresOn == null ? null : dbDate(doctor.sipExpiresOn!));
    final specialtyChanged = values['specialty_id'] != doctor.specialtyId;
    if (!nameChanged && !sipChanged && !specialtyChanged) return false;
    return repo.hasUpcomingAppointments(doctor.id);
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: widget.doctorId == null ? 'Tambah dokter' : 'Ubah dokter',
      body: FutureBuilder<_FormData>(
        future: _future,
        builder: (context, snap) => AsyncView<_FormData>(
          snapshot: snap,
          onRetry: _reload,
          builder: (context, data) => PartnerList(children: [_formBody(context, data)]),
        ),
      ),
    );
  }

  Widget _formBody(BuildContext context, _FormData data) {
    final doctor = data.doctor;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (doctor != null && doctor.status == DoctorStatus.approved)
            const Padding(
              padding: EdgeInsets.only(bottom: Gap.lg),
              child: Text('Mengubah nama, spesialisasi, atau SIP membuat dokter disembunyikan sampai admin memeriksanya lagi.'),
            ),
          TextFormField(
            key: const Key('doctor_name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nama dokter (dengan gelar)'),
            validator: (v) => V.length(v, 'Nama dokter', 3, 120),
          ),
          gapField,
          DropdownButtonFormField<int>(
            key: const Key('doctor_specialty'),
            initialValue: data.specialties.any((s) => s.id == _specialtyId) ? _specialtyId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Spesialisasi'),
            items: [for (final s in data.specialties) DropdownMenuItem(value: s.id, child: Text(s.name))],
            onChanged: (v) => _specialtyId = v,
            validator: (v) => v == null ? 'Pilih spesialisasi' : null,
          ),
          gapField,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('doctor_fee'),
                  controller: _fee,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tarif (Rp)'),
                  validator: V.money,
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: TextFormField(
                  key: const Key('doctor_slot'),
                  controller: _slot,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Durasi per pasien (menit)'),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 5 || n > 120) ? 'Isi 5 sampai 120' : null;
                  },
                ),
              ),
            ],
          ),
          gapField,
          TextFormField(
            key: const Key('doctor_bio'),
            controller: _bio,
            maxLines: 3,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Profil singkat (opsional)'),
          ),
          gapField,
          TextFormField(
            key: const Key('doctor_email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email akun dokter',
              helperText: 'Kode undangan hanya bisa dipakai akun dengan email ini.',
            ),
            validator: V.email,
          ),
          gapField,
          TextFormField(
            key: const Key('doctor_sip'),
            controller: _sip,
            decoration: const InputDecoration(labelText: 'Nomor SIP'),
            validator: (v) => V.length(v, 'Nomor SIP', 3, 60),
          ),
          gapField,
          DateField(fieldKey: 'doctor_sip_expires_on', controller: _sipExp, label: 'SIP berlaku sampai'),
          const SizedBox(height: Gap.lg),
          ErrorText(error),
          PrimaryButton(
            key: const Key('save_doctor'),
            label: doctor == null ? 'Tambah dokter' : 'Simpan',
            busy: busy,
            onPressed: () => _save(doctor),
          ),
        ],
      ),
    );
  }
}
