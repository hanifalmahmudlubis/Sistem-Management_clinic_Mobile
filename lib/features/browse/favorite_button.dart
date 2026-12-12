import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/safe_next.dart';
import '../../data/patient_repository.dart';
import '../../models/account.dart';
import '../../state/session.dart';

/// Hati favorit pada detail klinik. Tamu diajak masuk dulu; akun mitra tidak punya favorit.
class FavoriteButton extends StatefulWidget {
  final String clinicId;
  const FavoriteButton({super.key, required this.clinicId});

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  bool _on = false;
  bool _busy = false;
  bool _loaded = false;

  bool _isPatient(Session s) => s.stage == SessionStage.ready && s.role == Role.user && !s.viaPassword;

  @override
  void initState() {
    super.initState();
    final s = context.read<Session>();
    if (_isPatient(s)) _load();
  }

  Future<void> _load() async {
    try {
      final on = await context.read<PatientRepository>().isFavorite(widget.clinicId);
      if (mounted) setState(() => _on = on);
    } catch (_) {
      // Tanpa status awal, hati tampil kosong; mengetuk tetap bekerja.
    } finally {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _toggle() async {
    final session = context.read<Session>();
    if (!_isPatient(session)) {
      final here = GoRouter.of(context).routeInformationProvider.value.uri.toString();
      context.go(signInLocation(here));
      return;
    }
    if (_busy) return;
    final repo = context.read<PatientRepository>();
    final messenger = ScaffoldMessenger.of(context);
    final next = !_on;
    setState(() {
      _busy = true;
      _on = next;
    });
    try {
      await repo.setFavorite(widget.clinicId, next);
    } catch (e) {
      if (mounted) setState(() => _on = !next);
      messenger.showSnackBar(SnackBar(content: Text(toAppException(e).message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final role = session.role;
    if (session.stage == SessionStage.ready && !_isPatient(session) && role != null) return const SizedBox.shrink();
    return IconButton(
      key: const Key('favorite'),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      tooltip: _on ? 'Hapus dari favorit' : 'Simpan ke favorit',
      onPressed: _loaded || !_isPatient(session) ? _toggle : null,
      icon: Icon(_on ? Icons.favorite : Icons.favorite_border),
    );
  }
}
