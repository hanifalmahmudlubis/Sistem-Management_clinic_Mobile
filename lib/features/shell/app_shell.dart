import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/nav.dart';
import '../../data/clinic_repository.dart';
import '../../models/partner.dart';

/// Kerangka tab utama (tamu dan user). Tugas 6, 7, 11, dan 12 menambah tab mitra.
class AppShell extends StatelessWidget {
  final String location;
  final Widget child;
  const AppShell({super.key, required this.location, required this.child});

  static const _tabs = [
    (
      path: '/',
      label: 'Beranda',
      icon: Icons.home_outlined,
      selected: Icons.home,
    ),
    (
      path: '/janji',
      label: 'Janji',
      icon: Icons.event_outlined,
      selected: Icons.event,
    ),
    (
      path: '/riwayat',
      label: 'Riwayat',
      icon: Icons.history,
      selected: Icons.history,
    ),
    (
      path: '/akun',
      label: 'Akun',
      icon: Icons.person_outline,
      selected: Icons.person,
    ),
  ];

  int get _index {
    final i = _tabs.indexWhere((t) => t.path == location);
    return i < 0 ? 0 : i;
  }

  void _go(BuildContext context, int i) => context.go(_tabs[i].path);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: _index,
        onSelected: (i) => _go(context, i),
        items: [for (final t in _tabs) NavItem(t.label, t.icon, t.selected)],
      ),
    );
  }
}

/// Kerangka klinik yang sudah disetujui: Hari ini, Kalender, Dokter, Tagihan, Lainnya. Klinik yang belum disetujui
/// tidak mendapat navigasi ini (hanya status, profil, dan dokter lewat halamannya masing-masing).
class ClinicShell extends StatefulWidget {
  final String location;
  final Widget child;
  const ClinicShell({super.key, required this.location, required this.child});

  static const tabs = [
    (path: '/mitra/hari-ini', label: 'Hari ini', icon: Icons.today_outlined, selected: Icons.today),
    (path: '/mitra/kalender', label: 'Kalender', icon: Icons.calendar_month_outlined, selected: Icons.calendar_month),
    (path: '/mitra/dokter', label: 'Dokter', icon: Icons.medical_services_outlined, selected: Icons.medical_services),
    (path: '/mitra/tagihan', label: 'Tagihan', icon: Icons.receipt_long_outlined, selected: Icons.receipt_long),
    (path: '/mitra/lainnya', label: 'Lainnya', icon: Icons.more_horiz, selected: Icons.more_horiz),
  ];

  /// Halaman di bawah tab Lainnya (check-in, cuti, layanan, ...) ikut menyorot tab itu.
  static int indexFor(String location) {
    for (var i = 0; i < 4; i++) {
      if (location == tabs[i].path || location.startsWith('${tabs[i].path}/')) return i;
    }
    return 4;
  }

  @override
  State<ClinicShell> createState() => _ClinicShellState();
}

class _ClinicShellState extends State<ClinicShell> {
  bool _approved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await context.read<ClinicRepository>().myClinic();
      if (mounted) setState(() => _approved = c?.status == ClinicStatus.approved);
    } catch (_) {
      // Tanpa navigasi sampai berhasil dimuat; layar di dalamnya menampilkan galatnya sendiri.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: widget.child,
    bottomNavigationBar: !_approved
        ? null
        : FloatingNavBar(
            selectedIndex: ClinicShell.indexFor(widget.location),
            onSelected: (i) => context.go(ClinicShell.tabs[i].path),
            items: [for (final t in ClinicShell.tabs) NavItem(t.label, t.icon, t.selected)],
          ),
  );
}
