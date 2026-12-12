import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/reminders.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/patient_repository.dart';
import '../../models/account.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../auth/auth_widgets.dart';

/// Kata yang harus diketik (huruf besar, persis) sebelum tombol hapus aktif.
const deleteConfirmWord = 'HAPUS';

/// Akun > Hapus akun. Hanya untuk akun pasien; mitra (klinik, dokter, admin) diminta menghubungi admin.
/// Sesudah berhasil: data lokal dibersihkan (pilihan janji, pengingat) dan pengguna keluar.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> with SubmitMixin<DeleteAccountScreen> {
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  bool get _matches => _word.text == deleteConfirmWord;

  String? get _message => switch (errorCode) {
    'forbidden' || 'account_in_use' =>
      'Akun ini tidak bisa dihapus dari aplikasi (akun klinik, dokter, admin, atau yang terhubung ke klinik). Hubungi admin KlinikKu.',
    _ => error,
  };

  Future<bool> _confirm() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hapus akun sekarang?'),
          content: const Text('Tindakan ini tidak bisa dibatalkan.'),
          actions: [
            TextButton(key: const Key('dialog-cancel'), onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
            TextButton(
              key: const Key('dialog-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hapus akun'),
            ),
          ],
        ),
      ) ??
      false;

  bool _asking = false;

  Future<void> _delete() async {
    if (busy || _asking || !_matches) return;
    _asking = true;
    final ok = await _confirm();
    _asking = false;
    if (!ok || !mounted) return;
    final repo = context.read<PatientRepository>();
    final session = context.read<Session>();
    final draft = context.read<BookingDraft>();
    final scheduler = context.read<ReminderScheduler?>();
    final router = GoRouter.of(context);
    await submit(() async {
      try {
        await repo.deleteMyAccount();
      } catch (e) {
        // Jawaban hilang lalu mencoba lagi: server menjawab `forbidden` karena profil sudah tidak ada. Muat ulang sesi;
        // bila akunnya memang sudah hilang, anggap penghapusan berhasil. Selain itu (mis. akun mitra) tampilkan galatnya.
        if (toAppException(e).code != 'forbidden') rethrow;
        await session.refresh();
        final gone = session.account == null || session.stage == SessionStage.guest;
        if (!gone) rethrow;
      }
      // Akun sudah hilang di server; bersihkan perangkat. Kegagalan di sini tidak boleh tampil sebagai gagal hapus.
      draft.clear();
      try {
        await scheduler?.sync(const []);
      } catch (_) {}
      try {
        await session.signOut();
      } catch (_) {
        await session.refresh();
      }
      router.go('/');
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final t = Theme.of(context).textTheme;
    final isPatient = session.role == Role.user && !session.viaPassword;
    return Scaffold(
      appBar: AppBar(title: const Text('Hapus akun')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(Gap.lg),
            children: [
              if (!isPatient) ...[
                const Icon(Icons.info_outline, size: 40),
                const SizedBox(height: Gap.md),
                Text('Akun mitra tidak dihapus dari aplikasi', style: t.titleMedium, key: const Key('partner-notice')),
                const SizedBox(height: Gap.sm),
                const Text(
                  'Akun klinik, dokter, dan admin berkaitan dengan data klinik dan rekam medis. Hubungi admin KlinikKu untuk menghapusnya.',
                ),
              ] else ...[
                Text('Yang terjadi bila akun dihapus', style: t.titleMedium),
                const SizedBox(height: Gap.md),
                for (final s in const [
                  'Janji mendatang dibatalkan dan jamnya dibuka untuk pasien lain.',
                  'Profil, nomor telepon, profil kesehatan, favorit, pemberitahuan, dan ulasan Anda dihapus.',
                  'Nama dan nomor pada janji dan tagihan lama diganti menjadi "Akun dihapus".',
                  'Rekam medis tetap tersimpan pada dokter penulisnya dengan nama Anda saat kunjungan. Setelah akun dihapus, Anda tidak bisa lagi membukanya.',
                  'Anda keluar dari aplikasi. Mendaftar lagi dengan email yang sama membuat akun baru tanpa data lama.',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(padding: EdgeInsets.only(right: Gap.sm), child: Text('•')),
                        Expanded(child: Text(s)),
                      ],
                    ),
                  ),
                const SizedBox(height: Gap.lg),
                TextField(
                  key: const Key('confirm-word'),
                  controller: _word,
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Ketik HAPUS untuk melanjutkan',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: Gap.lg),
                ErrorText(_message),
                // Bukan PrimaryButton: tombol itu menampilkan indikator selama dialog konfirmasi terbuka.
                FilledButton.icon(
                  key: const Key('delete-account'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: _matches && !busy ? _delete : null,
                  icon: busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Icon(Icons.delete_outline),
                  label: const Text('Hapus akun saya', textAlign: TextAlign.center),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
