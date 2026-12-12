import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/doctor_repository.dart';
import '../../models/doctor_work.dart';
import '../../models/partner.dart';
import '../../state/session.dart';
import '../clinic/partner_widgets.dart';

/// Tab Akun dokter: nama, status akun, dan keluar.
class DoctorAccountScreen extends StatefulWidget {
  const DoctorAccountScreen({super.key});

  @override
  State<DoctorAccountScreen> createState() => _DoctorAccountScreenState();
}

class _DoctorAccountScreenState extends State<DoctorAccountScreen> {
  late Future<DoctorProfile> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<DoctorRepository>().me();
  }

  StatusLabel _status(DoctorProfile p) {
    if (p.isActive) {
      return const StatusLabel(label: 'Aktif', icon: Icons.verified, tone: StatusTone.good);
    }
    if (p.status == DoctorStatus.approved) {
      return const StatusLabel(label: 'Klinik belum aktif', icon: Icons.pause_circle_outline, tone: StatusTone.warn);
    }
    return const StatusLabel(label: 'Menunggu verifikasi ulang', icon: Icons.hourglass_top, tone: StatusTone.warn);
  }

  @override
  Widget build(BuildContext context) {
    final email = context.watch<Session>().email;
    return Scaffold(
      appBar: AppBar(title: const Text('Akun')),
      body: SafeArea(
        child: FutureBuilder<DoctorProfile>(
          future: _future,
          builder: (context, snap) => AsyncView<DoctorProfile>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = context.read<DoctorRepository>().me();
            }),
            builder: (context, p) => PartnerList(
              children: [
                Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                if (email != null) Text(email),
                const SizedBox(height: Gap.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: KeyedSubtree(key: const Key('doctor_status'), child: _status(p)),
                ),
                const SizedBox(height: Gap.xl),
                OutlinedButton.icon(
                  key: const Key('doctor_sign_out'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => context.read<Session>().signOut(),
                  icon: const Icon(Icons.logout),
                  label: const Text('Keluar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
