import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';

/// Janji berhasil dibuat: ringkasan dan kode booking untuk check-in di klinik.
class BookingDoneScreen extends StatefulWidget {
  final String id;
  const BookingDoneScreen({super.key, required this.id});

  @override
  State<BookingDoneScreen> createState() => _BookingDoneScreenState();
}

class _BookingDoneScreenState extends State<BookingDoneScreen> {
  late Future<Appointment> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().appointment(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Janji dibuat'), automaticallyImplyLeading: false),
      body: SafeArea(
        child: FutureBuilder<Appointment>(
          future: _future,
          builder: (context, snap) => AsyncView<Appointment>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = context.read<PatientRepository>().appointment(widget.id);
            }),
            builder: (context, a) => ContentWidth(child: _Body(a: a)),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final Appointment a;
  const _Body({required this.a});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Icon(Icons.check_circle_outline, size: 48, color: t.colorScheme.tertiary),
        const SizedBox(height: Gap.md),
        Text('Janji Anda sudah tercatat', style: t.textTheme.headlineSmall),
        const SizedBox(height: Gap.lg),
        Text(a.clinicName, style: t.textTheme.titleMedium),
        Text(a.doctorName),
        const SizedBox(height: Gap.sm),
        Text('${formatWibDateLong(a.startsAt)}, pukul ${formatWibTime(a.startsAt)} WIB', key: const Key('done-time')),
        if (a.bookingCode != null) ...[
          const SizedBox(height: Gap.xl),
          Text('Kode booking', style: t.textTheme.labelLarge),
          SelectableText(a.bookingCode!, key: const Key('booking-code'), style: t.textTheme.headlineMedium),
          const SizedBox(height: Gap.xs),
          Text('Tunjukkan kode ini ke petugas klinik saat tiba.', style: t.textTheme.bodyMedium),
        ],
        const SizedBox(height: Gap.xl),
        FilledButton(onPressed: () => context.go('/janji/${a.id}'), child: const Text('Lihat janji')),
        const SizedBox(height: Gap.sm),
        OutlinedButton(onPressed: () => context.go('/'), child: const Text('Ke beranda')),
      ],
    );
  }
}
