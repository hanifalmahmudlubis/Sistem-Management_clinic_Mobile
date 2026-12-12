import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/nav.dart';

/// Kerangka ruang kerja dokter: Antrean, Arsip, Jadwal, Akun.
class DoctorShell extends StatelessWidget {
  final String location;
  final Widget child;
  const DoctorShell({super.key, required this.location, required this.child});

  static const _tabs = [
    (
      path: '/dokter',
      label: 'Antrean',
      icon: Icons.groups_outlined,
      selected: Icons.groups,
    ),
    (
      path: '/dokter/arsip',
      label: 'Arsip',
      icon: Icons.folder_open_outlined,
      selected: Icons.folder,
    ),
    (
      path: '/dokter/jadwal',
      label: 'Jadwal',
      icon: Icons.calendar_month_outlined,
      selected: Icons.calendar_month,
    ),
    (
      path: '/dokter/akun',
      label: 'Akun',
      icon: Icons.person_outline,
      selected: Icons.person,
    ),
  ];

  int get _index {
    for (var i = _tabs.length - 1; i > 0; i--) {
      if (location == _tabs[i].path ||
          location.startsWith('${_tabs[i].path}/')) {
        return i;
      }
    }
    return 0;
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
