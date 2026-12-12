import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

/// Owner/admin mengatur role anggota. Owner tidak bisa diubah; diri sendiri tidak bisa diubah.
class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final me = s.user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Anggota & Role')),
      body: StreamView<List<AppUser>>(
        stream: s.repo!.members,
        deps: [s.repo!.clinicId],
        builder: (context, all) {
          final staff = all.where((u) => u.isStaff).toList();
          final patients = all.where((u) => !u.isStaff).toList();
          Widget row(AppUser u) {
            final locked = u.role == Roles.owner || u.uid == me.uid;
            return Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ListTile(
                leading: InitialsAvatar(u.name),
                title: Text(u.name),
                subtitle: Text(u.email),
                trailing: locked
                    ? Pill(label: Roles.labels[u.role]!, color: Theme.of(context).colorScheme.primary)
                    : DropdownButton<String>(
                        value: Roles.assignable.contains(u.role) ? u.role : null,
                        underline: const SizedBox.shrink(),
                        items: [for (final r in Roles.assignable) DropdownMenuItem(value: r, child: Text(Roles.labels[r]!))],
                        onChanged: (r) async {
                          if (r == null || r == u.role) return;
                          if (r == Roles.admin &&
                              !await confirm(
                                context,
                                title: 'Jadikan Admin?',
                                message: '${u.name} akan bisa mengubah pengaturan klinik dan role anggota.',
                              )) {
                            return;
                          }
                          if (context.mounted) {
                            await runAction(context, () => s.repo!.setRole(u.uid, r), success: 'Role ${u.name} → ${Roles.labels[r]}');
                          }
                        },
                      ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Staf baru: minta mereka daftar dengan kode klinik, lalu ubah role-nya di sini.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              SectionTitle('Staf (${staff.length})'),
              for (final u in staff) row(u),
              SectionTitle('Pasien dengan akun (${patients.length})'),
              if (patients.isEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Belum ada.')),
              for (final u in patients) row(u),
            ],
          );
        },
      ),
    );
  }
}
