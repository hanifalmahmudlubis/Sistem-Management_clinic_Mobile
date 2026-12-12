import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/patient_repository.dart';
import '../../models/clinic.dart';
import '../browse/clinic_widgets.dart';

/// Akun > Favorit: klinik yang disimpan. Klinik yang dibekukan atau izinnya berakhir tidak tampil.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late Future<List<ClinicSummary>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().favorites();
  }

  void _reload() {
    final next = context.read<PatientRepository>().favorites();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Favorit')),
    body: SafeArea(
      child: FutureBuilder<List<ClinicSummary>>(
        future: _future,
        builder: (context, snap) => AsyncView<List<ClinicSummary>>(
          snapshot: snap,
          onRetry: _reload,
          isEmpty: (l) => l.isEmpty,
          emptyTitle: 'Belum ada klinik favorit',
          emptyMessage: 'Ketuk ikon hati di halaman klinik untuk menyimpannya di sini.',
          builder: (context, list) => ContentWidth(
            child: ListView.separated(
              padding: const EdgeInsets.all(Gap.lg),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.md),
              itemBuilder: (context, i) => ClinicCard(clinic: list[i]),
            ),
          ),
        ),
      ),
    ),
  );
}
