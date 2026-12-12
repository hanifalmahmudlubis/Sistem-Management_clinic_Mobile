import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import '../../models/clinic.dart' show medanDistricts;
import '../../models/partner.dart';
import '../auth/auth_widgets.dart';
import 'partner_widgets.dart';
import 'sessions_editor.dart';

/// Profil klinik yang sudah disetujui. Deskripsi dan jam buka diubah langsung; nama, alamat, telepon kantor,
/// koordinat, izin, dan penanggung jawab hanya lewat usulan perubahan yang diperiksa admin.
class ClinicProfileScreen extends StatefulWidget {
  const ClinicProfileScreen({super.key});

  @override
  State<ClinicProfileScreen> createState() => _ClinicProfileScreenState();
}

class _ClinicProfileScreenState extends State<ClinicProfileScreen> {
  late Future<OwnClinic?> _future;
  final _description = TextEditingController();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<OwnClinic?> _load() async {
    final c = await context.read<ClinicRepository>().myClinic();
    if (c != null) _description.text = c.description ?? '';
    return c;
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Profil klinik',
      body: FutureBuilder<OwnClinic?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.done && !snap.hasError && snap.data == null) {
            return const MessageView(icon: Icons.local_hospital_outlined, title: 'Belum ada klinik');
          }
          return AsyncView<OwnClinic?>(snapshot: snap, onRetry: _reload, builder: (context, c) => _body(context, c!));
        },
      ),
    );
  }

  Widget _body(BuildContext context, OwnClinic c) {
    final t = Theme.of(context);
    final repo = context.read<ClinicRepository>();
    final approved = c.status == ClinicStatus.approved;
    final change = c.lastChange;
    return PartnerList(
      children: [
        Text(c.name ?? '', style: t.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Align(alignment: Alignment.centerLeft, child: clinicStatusLabel(c.status)),
        const SizedBox(height: Gap.lg),
        Text('Data terverifikasi', style: t.textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        _Info('Jenis', c.kind == 'utama' ? 'Klinik utama' : 'Klinik pratama'),
        _Info('Alamat', c.address ?? ''),
        _Info('Kecamatan', c.district ?? ''),
        _Info('Telepon kantor', c.phone ?? ''),
        _Info('Titik koordinat', c.lat == null || c.lng == null ? '' : '${c.lat}, ${c.lng}'),
        _Info('Nomor izin', c.license.licenseNo ?? ''),
        _Info('Izin berlaku sampai', dbToField(c.licenseExpiresOn)),
        _Info('NIB', c.license.nib ?? ''),
        _Info('Penanggung jawab', '${c.license.pjName ?? ''} · SIP ${c.license.pjSip ?? ''}'),
        const SizedBox(height: Gap.sm),
        if (change != null && change.pending)
          const ReasonCard(
            title: 'Usulan terkirim',
            reason: 'Usulan perubahan menunggu pemeriksaan admin. Data lama tetap tampil sampai disetujui.',
          )
        else ...[
          if (change != null && change.status == 'rejected' && change.reason != null)
            ReasonCard(title: 'Usulan sebelumnya ditolak', reason: change.reason!),
          if (approved)
            _ChangeRequest(clinic: c, onSent: _reload),
        ],
        if (approved) ...[
          const Divider(height: Gap.xxl),
          _FreeFields(description: _description, clinicId: c.id),
          const Divider(height: Gap.xxl),
          Text('Jam buka (WIB)', style: t.textTheme.titleMedium),
          const SizedBox(height: Gap.sm),
          WeeklyHoursEditor(
            initial: c.openingHours.byDay,
            saveLabel: 'Simpan jam buka',
            onSave: (h) => repo.updateProfile(c.id, openingHours: h),
          ),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: Gap.lg),
            child: Text('Profil tidak bisa diubah selama klinik dibekukan.'),
          ),
      ],
    );
  }
}

class _Info extends StatelessWidget {
  final String label;
  final String value;
  const _Info(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Gap.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        Text(value.isEmpty ? '-' : value, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );
}

class _FreeFields extends StatefulWidget {
  final TextEditingController description;
  final String clinicId;
  const _FreeFields({required this.description, required this.clinicId});

  @override
  State<_FreeFields> createState() => _FreeFieldsState();
}

class _FreeFieldsState extends State<_FreeFields> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  String? _saved;

  Future<void> _save() async {
    setState(() => _saved = null);
    if (!_form.currentState!.validate()) return;
    final repo = context.read<ClinicRepository>();
    await submit(() async {
      await repo.updateProfile(widget.clinicId, description: widget.description.text.trim());
      if (mounted) setState(() => _saved = 'Profil tersimpan.');
    });
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Deskripsi dan layanan', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        TextFormField(
          key: const Key('description'),
          controller: widget.description,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(labelText: 'Deskripsi dan layanan'),
        ),
        ErrorText(error),
        if (_saved != null) Padding(padding: const EdgeInsets.only(bottom: Gap.sm), child: Text(_saved!)),
        PrimaryButton(key: const Key('save_profile'), label: 'Simpan profil', busy: busy, onPressed: _save),
      ],
    ),
  );
}

/// Formulir usulan perubahan. Hanya kolom yang berbeda dari data sekarang yang dikirim.
class _ChangeRequest extends StatefulWidget {
  final OwnClinic clinic;
  final VoidCallback onSent;
  const _ChangeRequest({required this.clinic, required this.onSent});

  @override
  State<_ChangeRequest> createState() => _ChangeRequestState();
}

class _ChangeRequestState extends State<_ChangeRequest> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  bool _open = false;
  late final OwnClinic c = widget.clinic;
  late final _name = TextEditingController(text: c.name ?? '');
  late final _address = TextEditingController(text: c.address ?? '');
  late String? _district = medanDistricts.contains(c.district) ? c.district : null;
  late final _phone = TextEditingController(text: c.phone ?? '');
  late final _lat = TextEditingController(text: c.lat?.toString() ?? '');
  late final _lng = TextEditingController(text: c.lng?.toString() ?? '');
  late final _licenseNo = TextEditingController(text: c.license.licenseNo ?? '');
  late final _licenseExp = TextEditingController(text: dbToField(c.licenseExpiresOn));
  late final _nib = TextEditingController(text: c.license.nib ?? '');
  late final _pjName = TextEditingController(text: c.license.pjName ?? '');
  late final _pjSip = TextEditingController(text: c.license.pjSip ?? '');
  late final _pjSipExp = TextEditingController(text: dbToField(c.license.pjSipExpiresOn));

  @override
  void dispose() {
    for (final x in [_name, _address, _phone, _lat, _lng, _licenseNo, _licenseExp, _nib, _pjName, _pjSip, _pjSipExp]) {
      x.dispose();
    }
    super.dispose();
  }

  static String? _optional(String? v, String? Function(String?) check) => (v ?? '').trim().isEmpty ? null : check(v);

  static double? _number(String v) => double.tryParse(v.trim().replaceAll(',', '.'));

  static String? _coord(String? v, double max) {
    final n = _number(v ?? '');
    return (n == null || n.abs() > max) ? 'Koordinat tidak valid' : null;
  }

  Map<String, Object?> _diff() {
    final out = <String, Object?>{};
    void text(String key, TextEditingController ctl, String? current, [String Function(String)? norm]) {
      final v = (norm ?? tidy)(ctl.text);
      if (v.isNotEmpty && v != (current ?? '')) out[key] = v;
    }

    void date(String key, TextEditingController ctl, DateTime? current) {
      final v = fieldToDb(ctl.text);
      if (v != null && v != (current == null ? null : dbDate(current))) out[key] = v;
    }

    text('name', _name, c.name);
    text('address', _address, c.address);
    if (_district != null && _district != c.district) out['district'] = _district;
    text('phone', _phone, c.phone, normalizePhone);
    // Koordinat dikirim berpasangan bila salah satunya berubah.
    final lat = _number(_lat.text), lng = _number(_lng.text);
    if (lat != null && lng != null && (lat != c.lat || lng != c.lng)) {
      out['lat'] = lat;
      out['lng'] = lng;
    }
    text('license_no', _licenseNo, c.license.licenseNo);
    date('license_expires_on', _licenseExp, c.licenseExpiresOn);
    text('nib', _nib, c.license.nib, normalizeNib);
    text('pj_name', _pjName, c.license.pjName);
    text('pj_sip', _pjSip, c.license.pjSip);
    date('pj_sip_expires_on', _pjSipExp, c.license.pjSipExpiresOn);
    return out;
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final fields = _diff();
    if (fields.isEmpty) {
      setState(() => error = 'Belum ada data yang diubah.');
      return;
    }
    final repo = context.read<ClinicRepository>();
    await submit(() async {
      await repo.requestChange(fields);
      widget.onSent();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return OutlinedButton(
        key: const Key('open_change'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () => setState(() => _open = true),
        child: const Text('Ajukan perubahan data'),
      );
    }
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Usulan perubahan', style: Theme.of(context).textTheme.titleMedium),
          const Text('Perubahan di bawah dikirim sebagai usulan dan menunggu persetujuan admin.'),
          const Text('Data lama tetap tampil sampai disetujui.'),
          gapField,
          TextFormField(
            key: const Key('change_name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nama klinik'),
            validator: (v) => V.length(v, 'Nama klinik', 3, 120),
          ),
          gapField,
          TextFormField(
            key: const Key('change_address'),
            controller: _address,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Alamat'),
            validator: (v) => V.length(v, 'Alamat', 5, 300),
          ),
          gapField,
          DropdownButtonFormField<String>(
            key: const Key('change_district'),
            initialValue: _district,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Kecamatan'),
            items: [for (final d in medanDistricts) DropdownMenuItem(value: d, child: Text(d))],
            onChanged: (v) => _district = v,
          ),
          gapField,
          TextFormField(
            key: const Key('change_phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Telepon kantor'),
            validator: (v) => _optional(v, V.officePhone),
          ),
          gapField,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('change_lat'),
                  controller: _lat,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Lintang'),
                  validator: (v) => _optional(v, (x) => _coord(x, 90)),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: TextFormField(
                  key: const Key('change_lng'),
                  controller: _lng,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Bujur'),
                  validator: (v) => _optional(v, (x) => _coord(x, 180)),
                ),
              ),
            ],
          ),
          gapField,
          TextFormField(
            key: const Key('change_license_no'),
            controller: _licenseNo,
            decoration: const InputDecoration(labelText: 'Nomor izin klinik'),
            validator: (v) => _optional(v, (x) => V.length(x, 'Nomor izin', 3, 60)),
          ),
          gapField,
          TextFormField(
            key: const Key('change_license_expires_on'),
            controller: _licenseExp,
            decoration: const InputDecoration(labelText: 'Izin berlaku sampai', hintText: 'HH-BB-TTTT'),
            validator: (v) => _optional(v, V.date),
          ),
          gapField,
          TextFormField(
            key: const Key('change_nib'),
            controller: _nib,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'NIB (13 angka)'),
            validator: (v) => _optional(v, V.nib),
          ),
          gapField,
          TextFormField(
            key: const Key('change_pj_name'),
            controller: _pjName,
            decoration: const InputDecoration(labelText: 'Nama dokter penanggung jawab'),
            validator: (v) => _optional(v, (x) => V.length(x, 'Nama penanggung jawab', 3, 120)),
          ),
          gapField,
          TextFormField(
            key: const Key('change_pj_sip'),
            controller: _pjSip,
            decoration: const InputDecoration(labelText: 'Nomor SIP penanggung jawab'),
            validator: (v) => _optional(v, (x) => V.length(x, 'Nomor SIP', 3, 60)),
          ),
          gapField,
          TextFormField(
            key: const Key('change_pj_sip_expires_on'),
            controller: _pjSipExp,
            decoration: const InputDecoration(labelText: 'SIP berlaku sampai', hintText: 'HH-BB-TTTT'),
            validator: (v) => _optional(v, V.date),
          ),
          gapField,
          ErrorText(error),
          PrimaryButton(key: const Key('send_change'), label: 'Kirim usulan', busy: busy, onPressed: _send),
        ],
      ),
    );
  }
}
