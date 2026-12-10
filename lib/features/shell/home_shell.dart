import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/logic.dart';
import '../../state/session.dart';
import '../appointments/appointments_screen.dart';
import '../billing/invoices_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../patient/patient_history_screen.dart';
import '../patient/patient_home_screen.dart';
import '../patients/patients_screen.dart';
import '../settings/more_screen.dart';
import '../settings/profile_screen.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.page);
  final String label;
  final IconData icon, selectedIcon;
  final Widget page;
}

/// Navigasi bawah sesuai role (maks 5 item).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  List<_Tab> _tabsFor(String role) {
    if (role == Roles.patient) {
      return const [
        _Tab('Beranda', Icons.home_outlined, Icons.home, PatientHomeScreen()),
        _Tab('Janji Saya', Icons.event_note_outlined, Icons.event_note, AppointmentsScreen(mine: true)),
        _Tab('Riwayat', Icons.history_outlined, Icons.history, PatientHistoryScreen()),
        _Tab('Profil', Icons.person_outline, Icons.person, ProfileScreen()),
      ];
    }
    return [
      const _Tab('Dashboard', Icons.space_dashboard_outlined, Icons.space_dashboard, DashboardScreen()),
      const _Tab('Janji', Icons.event_note_outlined, Icons.event_note, AppointmentsScreen()),
      const _Tab('Pasien', Icons.people_outline, Icons.people, PatientsScreen()),
      if (Roles.canBill(role)) const _Tab('Tagihan', Icons.receipt_long_outlined, Icons.receipt_long, InvoicesScreen()),
      const _Tab('Lainnya', Icons.menu, Icons.menu_open, MoreScreen()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final role = context.select<Session, String>((s) => s.user!.role);
    final tabs = _tabsFor(role);
    final index = _index.clamp(0, tabs.length - 1); // role bisa berubah saat aplikasi terbuka
    return Scaffold(
      body: IndexedStack(index: index, children: [for (final t in tabs) t.page]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.label)],
      ),
    );
  }
}
