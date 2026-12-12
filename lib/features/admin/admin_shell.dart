import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/nav.dart';

/// Kerangka panel admin: navigasi bawah Ringkasan, Antrean, Klinik, Laporan, Log.
class AdminShell extends StatelessWidget {
  final String location;
  final Widget child;
  const AdminShell({super.key, required this.location, required this.child});

  static const _tabs = [
    (
      path: '/admin',
      label: 'Ringkasan',
      icon: Icons.dashboard_outlined,
      selected: Icons.dashboard,
    ),
    (
      path: '/admin/antrean',
      label: 'Antrean',
      icon: Icons.inbox_outlined,
      selected: Icons.inbox,
    ),
    (
      path: '/admin/klinik',
      label: 'Klinik',
      icon: Icons.local_hospital_outlined,
      selected: Icons.local_hospital,
    ),
    (
      path: '/admin/laporan',
      label: 'Laporan',
      icon: Icons.flag_outlined,
      selected: Icons.flag,
    ),
    (
      path: '/admin/log',
      label: 'Log',
      icon: Icons.history,
      selected: Icons.history,
    ),
  ];

  int get _index {
    final i = _tabs.indexWhere((t) => t.path == location);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: child,
    bottomNavigationBar: FloatingNavBar(
      selectedIndex: _index,
      onSelected: (i) => context.go(_tabs[i].path),
      items: [for (final t in _tabs) NavItem(t.label, t.icon, t.selected)],
    ),
  );
}
