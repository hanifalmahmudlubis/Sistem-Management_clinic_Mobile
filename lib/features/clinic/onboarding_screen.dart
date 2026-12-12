import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import '../../models/clinic.dart' show medanDistricts;
import '../../models/partner.dart';
import '../auth/auth_widgets.dart';
import 'partner_widgets.dart';

const _stepTitles = ['Data klinik', 'Izin dan penanggung jawab', 'Kontak dan pernyataan'];

/// Pendaftaran klinik tiga langkah. Setiap langkah disimpan sebagai draf sebelum lanjut.
class OnboardingScreen extends StatefulWidget {
  /// Entri direktori OSM yang diklaim (opsional): nama, kecamatan, dan titik terisi.
  final String? directoryId;
  const OnboardingScreen({super.key, this.directoryId});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with SubmitMixin {
  late Future<OwnClinic> _future;
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>(), GlobalKey<FormState>()];
  int _step = 0;

  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _licenseNo = TextEditingController();
  final _licenseExp = TextEditingController();
  final _nib = TextEditingController();
  final _pjName = TextEditingController();
  final _pjSip = TextEditingController();
  final _pjSipExp = TextEditingController();
  final _contactName = TextEditingController();
  final _contactPhone = TextEditingController();
  String? _kind;
  String? _district;
  bool _declared = false;
  String? _declaredError;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name, _address, _phone, _lat, _lng, _licenseNo, _licenseExp, _nib, _pjName, _pjSip, _pjSipExp, //
      _contactName, _contactPhone,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<OwnClinic> _load() async {
    final repo = context.read<ClinicRepository>();
    var c = await repo.myClinic();
    if (c == null) {
      await repo.startClinic(directoryId: widget.directoryId);
      c = await repo.myClinic();
    }
    if (c == null) throw businessError('not_found');
    _fill(c);
    return c;
  }

  void _fill(OwnClinic c) {
    _name.text = c.name ?? '';
    _address.text = c.address ?? '';
    _phone.text = c.phone ?? '';
    _lat.text = c.lat?.toString() ?? '';
    _lng.text = c.lng?.toString() ?? '';
    _kind = c.kind;
    _district = medanDistricts.contains(c.district) ? c.district : null;
    _licenseNo.text = c.license.licenseNo ?? '';
    _licenseExp.text = dbToField(c.licenseExpiresOn);
    _nib.text = c.license.nib ?? '';
    _pjName.text = c.license.pjName ?? '';
    _pjSip.text = c.license.pjSip ?? '';
    _pjSipExp.text = dbToField(c.license.pjSipExpiresOn);
    _contactName.text = c.license.contactName ?? '';
    _contactPhone.text = c.license.contactPhone ?? '';
    _declared = c.license.declared;
  }

  void _retry() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  Map<String, Object?> _fieldsFor(int step) => switch (step) {
    0 => {
      'name': tidy(_name.text),
      'kind': _kind,
      'address': tidy(_address.text),
      'district': _district,
      'phone': normalizePhone(_phone.text),
      'lat': double.tryParse(_lat.text.trim().replaceAll(',', '.')),
      'lng': double.tryParse(_lng.text.trim().replaceAll(',', '.')),
    },
    1 => {
      'license_no': tidy(_licenseNo.text),
      'license_expires_on': fieldToDb(_licenseExp.text),
      'nib': normalizeNib(_nib.text),
      'pj_name': tidy(_pjName.text),
      'pj_sip': tidy(_pjSip.text),
      'pj_sip_expires_on': fieldToDb(_pjSipExp.text),
    },
    _ => {
      'contact_name': tidy(_contactName.text),
      'contact_phone': normalizePhone(_contactPhone.text),
      'declared': _declared,
    },
  };

  Future<void> _next() async {
    if (!_forms[_step].currentState!.validate()) return;
    final repo = context.read<ClinicRepository>();
    final fields = _fieldsFor(_step);
    await submit(() async {
      await repo.saveDraft(fields);
      if (mounted) setState(() => _step++);
    });
  }

  Future<void> _send() async {
    final valid = _forms[2].currentState!.validate();
    setState(() => _declaredError = _declared ? null : 'Centang pernyataan bahwa data benar.');
    if (!valid || !_declared) return;
    final repo = context.read<ClinicRepository>();
    final fields = _fieldsFor(2);
    await submit(() async {
      await repo.saveDraft(fields);
      await repo.submit();
      if (mounted) context.go('/mitra/status');
    });
  }

  String? _coord(String? v, double max) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final n = double.tryParse(t.replaceAll(',', '.'));
    return (n == null || n.abs() > max) ? 'Koordinat tidak valid' : null;
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Daftarkan klinik',
      body: FutureBuilder<OwnClinic>(
        future: _future,
        builder: (context, snap) => AsyncView<OwnClinic>(
          snapshot: snap,
          onRetry: _retry,
          builder: (context, c) => c.status.editable
              ? _form(context, c)
              : MessageView(
                  icon: Icons.assignment_turned_in_outlined,
                  title: 'Pendaftaran sudah dikirim',
                  message: 'Lihat status pemeriksaan di halaman status klinik.',
                  actionLabel: 'Lihat status',
                  onAction: () => context.go('/mitra/status'),
                ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, OwnClinic c) {
    final t = Theme.of(context);
    return PartnerList(
      children: [
        Text('Langkah ${_step + 1} dari 3', style: t.textTheme.labelLarge),
        const SizedBox(height: Gap.xs),
        Text(_stepTitles[_step], style: t.textTheme.headlineSmall),
        if (c.status == ClinicStatus.needsRevision && c.statusReason != null)
          ReasonCard(title: 'Yang perlu diperbaiki', reason: c.statusReason!),
        const SizedBox(height: Gap.lg),
        Form(key: _forms[_step], child: Column(children: _fieldsWidgets())),
        const SizedBox(height: Gap.lg),
        ErrorText(error),
        if (_step < 2)
          PrimaryButton(key: const Key('next'), label: 'Simpan dan lanjut', busy: busy, onPressed: _next)
        else
          PrimaryButton(key: const Key('submit'), label: 'Kirim pengajuan', busy: busy, onPressed: _send),
        if (_step > 0) ...[
          const SizedBox(height: Gap.sm),
          OutlinedButton(
            key: const Key('back'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: busy ? null : () => setState(() => _step--),
            child: const Text('Kembali'),
          ),
        ],
        const SizedBox(height: Gap.md),
        Text(
          'Isian tersimpan sebagai draf di setiap langkah. Data izin hanya dilihat Anda dan admin KlinikKu.',
          style: t.textTheme.bodySmall,
        ),
      ],
    );
  }

  List<Widget> _fieldsWidgets() => switch (_step) {
    0 => [
      TextFormField(
        key: const Key('name'),
        controller: _name,
        decoration: const InputDecoration(labelText: 'Nama klinik'),
        validator: (v) => V.length(v, 'Nama klinik', 3, 120),
      ),
      gapField,
      DropdownButtonFormField<String>(
        key: const Key('kind'),
        initialValue: _kind,
        decoration: const InputDecoration(labelText: 'Jenis klinik'),
        items: const [
          DropdownMenuItem(value: 'pratama', child: Text('Pratama')),
          DropdownMenuItem(value: 'utama', child: Text('Utama')),
        ],
        onChanged: (v) => _kind = v,
        validator: (v) => v == null ? 'Pilih jenis klinik' : null,
      ),
      gapField,
      TextFormField(
        key: const Key('address'),
        controller: _address,
        maxLines: 2,
        decoration: const InputDecoration(labelText: 'Alamat'),
        validator: (v) => V.length(v, 'Alamat', 5, 300),
      ),
      gapField,
      DropdownButtonFormField<String>(
        key: const Key('district'),
        initialValue: _district,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Kecamatan'),
        items: [for (final d in medanDistricts) DropdownMenuItem(value: d, child: Text(d))],
        onChanged: (v) => _district = v,
        validator: (v) => v == null ? 'Pilih kecamatan' : null,
      ),
      gapField,
      TextFormField(
        key: const Key('phone'),
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Telepon kantor'),
        validator: V.officePhone,
      ),
      gapField,
      Row(
        children: [
          Expanded(
            child: TextFormField(
              key: const Key('lat'),
              controller: _lat,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Lintang (opsional)'),
              validator: (v) => _coord(v, 90),
            ),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: TextFormField(
              key: const Key('lng'),
              controller: _lng,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Bujur (opsional)'),
              validator: (v) => _coord(v, 180),
            ),
          ),
        ],
      ),
    ],
    1 => [
      TextFormField(
        key: const Key('license_no'),
        controller: _licenseNo,
        decoration: const InputDecoration(labelText: 'Nomor izin klinik'),
        validator: (v) => V.length(v, 'Nomor izin', 3, 60),
      ),
      gapField,
      DateField(fieldKey: 'license_expires_on', controller: _licenseExp, label: 'Izin berlaku sampai'),
      gapField,
      TextFormField(
        key: const Key('nib'),
        controller: _nib,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'NIB (13 angka)'),
        validator: V.nib,
      ),
      gapField,
      TextFormField(
        key: const Key('pj_name'),
        controller: _pjName,
        decoration: const InputDecoration(labelText: 'Nama dokter penanggung jawab'),
        validator: (v) => V.length(v, 'Nama penanggung jawab', 3, 120),
      ),
      gapField,
      TextFormField(
        key: const Key('pj_sip'),
        controller: _pjSip,
        decoration: const InputDecoration(labelText: 'Nomor SIP penanggung jawab'),
        validator: (v) => V.length(v, 'Nomor SIP', 3, 60),
      ),
      gapField,
      DateField(fieldKey: 'pj_sip_expires_on', controller: _pjSipExp, label: 'SIP berlaku sampai'),
    ],
    _ => [
      TextFormField(
        key: const Key('contact_name'),
        controller: _contactName,
        decoration: const InputDecoration(labelText: 'Nama penanggung jawab akun'),
        validator: (v) => V.length(v, 'Nama penanggung jawab akun', 2, 100),
      ),
      gapField,
      TextFormField(
        key: const Key('contact_phone'),
        controller: _contactPhone,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Nomor HP penanggung jawab akun'),
        validator: V.phone,
      ),
      gapField,
      CheckboxListTile(
        key: const Key('declared'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _declared,
        onChanged: (v) => setState(() {
          _declared = v ?? false;
          if (_declared) _declaredError = null;
        }),
        title: const Text('Saya menyatakan data di atas benar dan bisa dipertanggungjawabkan.'),
        subtitle: _declaredError == null
            ? null
            : Text(_declaredError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ),
    ],
  };
}
